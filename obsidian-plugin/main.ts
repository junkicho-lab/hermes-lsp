import {
  App, Editor, EditorPosition, EditorSuggest, EditorSuggestContext,
  EditorSuggestTriggerInfo, ItemView, Notice, Plugin, PluginSettingTab,
  Setting, SuggestModal, WorkspaceLeaf, requestUrl,
} from "obsidian";

interface HermesSettings { apiUrl: string; }
const DEFAULT_SETTINGS: HermesSettings = { apiUrl: "http://localhost:3000" };
const DIAG_VIEW = "hermes-diagnostics";

interface NoteItem { slug: string; title: string; area?: string; path?: string; score?: number; }
interface Diagnostic { severity: string; code: string; message: string; slug?: string; target?: string; score?: number; }

export default class HermesPlugin extends Plugin {
  settings: HermesSettings = DEFAULT_SETTINGS;

  async onload() {
    await this.loadSettings();

    const h = await this.api("/health");
    if (h && h.ok) new Notice(`Hermes LSP 연결됨 · 노트 ${h.notes}개`);
    else new Notice("Hermes LSP 서버에 연결 못함 — rails server(-p 3411) 확인");

    this.registerEditorSuggest(new LinkSuggest(this.app, this));

    this.registerView(DIAG_VIEW, (leaf) => new DiagnosticsView(leaf, this));
    this.addRibbonIcon("brain", "Hermes 진단", () => this.activateDiagnostics());
    this.addCommand({ id: "open-diagnostics", name: "진단 패널 열기", callback: () => this.activateDiagnostics() });
    this.addCommand({ id: "semantic-search", name: "의미 검색", callback: () => new SearchModal(this.app, this).open() });
    this.addCommand({
      id: "insert-semantic-link",
      name: "의미 링크 삽입 (현재 줄/입력 기반)",
      editorCallback: (editor: Editor) => new LinkPickModal(this.app, this, editor).open(),
    });

    this.registerEvent(this.app.workspace.on("file-open", () => this.refreshDiagnostics()));
    this.addSettingTab(new HermesSettingTab(this.app, this));
  }

  async api(path: string, body?: unknown): Promise<any> {
    try {
      const res = await requestUrl({
        url: this.settings.apiUrl + path,
        method: body ? "POST" : "GET",
        contentType: "application/json",
        body: body ? JSON.stringify(body) : undefined,
        throw: false,
      });
      return res.status >= 200 && res.status < 300 ? res.json : null;
    } catch (_e) {
      return null;
    }
  }

  async activateDiagnostics() {
    const { workspace } = this.app;
    let leaf: WorkspaceLeaf | null = workspace.getLeavesOfType(DIAG_VIEW)[0] ?? null;
    if (!leaf) {
      leaf = workspace.getRightLeaf(false);
      if (leaf) await leaf.setViewState({ type: DIAG_VIEW, active: true });
    }
    if (leaf) workspace.revealLeaf(leaf);
    this.refreshDiagnostics();
  }

  async refreshDiagnostics() {
    const leaf = this.app.workspace.getLeavesOfType(DIAG_VIEW)[0];
    const view = leaf ? (leaf.view as DiagnosticsView) : null;
    if (!view) return;
    const file = this.app.workspace.getActiveFile();
    if (!file) { view.render([]); return; }
    const data = await this.api("/diagnostics", { path: file.path });
    view.render((data && data.diagnostics) || [], file.path);
  }

  async loadSettings() { this.settings = Object.assign({}, DEFAULT_SETTINGS, await this.loadData()); }
  async saveSettings() { await this.saveData(this.settings); }
}

// ── [[ 의미 자동완성 ─────────────────────────────────────────
class LinkSuggest extends EditorSuggest<NoteItem> {
  constructor(app: App, private plugin: HermesPlugin) { super(app); }

  // 코어가 [[ 를 소유하므로 ;; 를 의미 링크 트리거로 사용 (;;개념 → [[slug]])
  onTrigger(cursor: EditorPosition, editor: Editor): EditorSuggestTriggerInfo | null {
    const before = editor.getLine(cursor.line).slice(0, cursor.ch);
    const m = before.match(/;;([^\s\]]*)$/);
    if (!m) return null;
    return { start: { line: cursor.line, ch: cursor.ch - m[1].length - 2 }, end: cursor, query: m[1] };
  }

  async getSuggestions(ctx: EditorSuggestContext): Promise<NoteItem[]> {
    const query = (ctx.query && ctx.query.trim()) || ctx.editor.getLine(ctx.start.line);
    console.log("[hermes] getSuggestions query=", query);
    const data = await this.plugin.api("/completion", { text: query, limit: 8 });
    return (data && data.items) || [];
  }

  renderSuggestion(item: NoteItem, el: HTMLElement) {
    el.addClass("hermes-sug");
    el.createDiv({ text: item.title, cls: "hermes-sug-title" });
    const meta = [item.area, item.score != null ? `유사도 ${item.score}` : null].filter(Boolean).join("  ·  ");
    if (meta) el.createDiv({ text: meta, cls: "hermes-sug-meta" });
  }

  selectSuggestion(item: NoteItem): void {
    const ctx = this.context;
    if (!ctx) return;
    const text = `[[${item.slug}]]`;
    ctx.editor.replaceRange(text, ctx.start, ctx.end);
    ctx.editor.setCursor({ line: ctx.start.line, ch: ctx.start.ch + text.length });
  }
}

// ── 진단 사이드 패널 ─────────────────────────────────────────
class DiagnosticsView extends ItemView {
  constructor(leaf: WorkspaceLeaf, private plugin: HermesPlugin) { super(leaf); }
  getViewType() { return DIAG_VIEW; }
  getDisplayText() { return "Hermes 진단"; }
  getIcon() { return "brain"; }
  async onOpen() { this.render([]); }

  render(diags: Diagnostic[], path?: string) {
    const c = this.contentEl;
    c.empty();
    c.createEl("h4", { text: "Hermes 진단" });
    if (path) c.createEl("div", { text: path, cls: "hermes-diag-path" });
    if (!diags.length) { c.createEl("div", { text: "문제 없음 ✅", cls: "hermes-diag-ok" }); return; }
    for (const d of diags) {
      const row = c.createDiv({ cls: `hermes-diag hermes-${d.severity}` });
      row.createSpan({ text: (d.code === "broken-link" ? "🔗 " : "🟰 ") + d.message });
      if (d.slug) {
        row.addClass("hermes-clickable");
        row.onclick = () => this.openSlug(d.slug as string);
      }
    }
  }

  openSlug(slug: string) {
    const file = this.app.vault.getMarkdownFiles().find((f) => f.basename === slug);
    if (file) this.app.workspace.getLeaf(false).openFile(file);
  }
}

// ── 의미 검색 모달 ───────────────────────────────────────────
class SearchModal extends SuggestModal<NoteItem> {
  constructor(app: App, private plugin: HermesPlugin) { super(app); this.setPlaceholder("Hermes 의미 검색…"); }

  async getSuggestions(query: string): Promise<NoteItem[]> {
    if (query.trim().length < 2) return [];
    const data = await this.plugin.api(`/search?q=${encodeURIComponent(query)}&limit=10`);
    return (data && data.items) || [];
  }

  renderSuggestion(item: NoteItem, el: HTMLElement) {
    el.createEl("div", { text: item.title });
    const meta = [item.area, item.score != null ? `유사도 ${item.score}` : null].filter(Boolean).join("  ·  ");
    el.createEl("small", { text: meta });
  }

  onChooseSuggestion(item: NoteItem) {
    const file = this.app.vault.getMarkdownFiles().find((f) => f.basename === item.slug);
    if (file) this.app.workspace.getLeaf(false).openFile(file);
  }
}

// ── 의미 링크 삽입 ([[ 충돌 우회) ─────────────────────────────
class LinkPickModal extends SuggestModal<NoteItem> {
  constructor(app: App, private plugin: HermesPlugin, private editor: Editor) {
    super(app);
    this.setPlaceholder("개념 입력 → 의미적으로 관련된 노트 제안 (선택 시 [[링크]] 삽입)");
  }

  async getSuggestions(query: string): Promise<NoteItem[]> {
    const text = query.trim() || this.editor.getLine(this.editor.getCursor().line);
    if (!text || text.length < 2) return [];
    const data = await this.plugin.api("/completion", { text, limit: 8 });
    return (data && data.items) || [];
  }

  renderSuggestion(item: NoteItem, el: HTMLElement) {
    el.createEl("div", { text: item.title });
    const meta = [item.area, item.score != null ? `유사도 ${item.score}` : null].filter(Boolean).join("  ·  ");
    if (meta) el.createEl("small", { text: meta });
  }

  onChooseSuggestion(item: NoteItem) {
    this.editor.replaceSelection(`[[${item.slug}]]`);
  }
}

// ── 설정 ─────────────────────────────────────────────────────
class HermesSettingTab extends PluginSettingTab {
  constructor(app: App, private plugin: HermesPlugin) { super(app, plugin); }
  display() {
    const { containerEl } = this;
    containerEl.empty();
    new Setting(containerEl)
      .setName("API URL")
      .setDesc("hermes-lsp 서버 주소 (기본 http://localhost:3411)")
      .addText((t) =>
        t.setValue(this.plugin.settings.apiUrl).onChange(async (v) => {
          this.plugin.settings.apiUrl = v.trim();
          await this.plugin.saveSettings();
        })
      );
  }
}
