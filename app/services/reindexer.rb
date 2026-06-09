require "pathname"
require "set"

# 볼트 MD → Postgres 미러. 읽기 전용(볼트 락 불필요). 증분(content_hash).
class Reindexer
  SKIP_DIRS = %w[.git .obsidian .vault.lock node_modules].freeze

  def initialize(vault_path: ENV.fetch("VAULT_PATH", File.expand_path("~/test-vault")))
    @vault = Pathname.new(vault_path)
  end

  def run
    @stats = { notes_upserted: 0, notes_skipped: 0, notes_embedded: 0, raws: 0, links: 0,
               resolved: 0, external: 0, broken: 0 }
    upsert_notes
    upsert_raws
    resolve_links
    update_raw_status
    @stats
  end

  private

  def rel(abs) = Pathname.new(abs).relative_path_from(@vault).to_s

  def md_files(subdir)
    Dir.glob(@vault.join(subdir, "**", "*.md")).reject { |p| skip?(p) }
  end

  def skip?(path) = SKIP_DIRS.any? { |d| path.include?("/#{d}/") }

  # ── canonical → notes (임베딩) ──────────────────────────────
  def upsert_notes
    md_files("canonical").each do |abs|
      path = rel(abs)
      parsed = VaultParser.parse_file(abs)
      note = Note.find_or_initialize_by(path: path)

      if note.persisted? && note.content_hash == parsed.content_hash
        @stats[:notes_skipped] += 1
        next
      end

      fm = parsed.frontmatter
      note.assign_attributes(
        slug:             File.basename(path, ".md"),
        title:            parsed.title,
        area:             fm["area"],
        trust_tier:       fm["trust_tier"],
        origin:           fm["origin"],
        source_type:      fm["source_type"],
        source_key:       fm["source_key"],
        captured_at:      fm["captured_at"],
        produced_at:      fm["produced_at"],
        agent:            fm["agent"],
        model:            fm["model"],
        session:          fm["session"],
        produced_by_task: fm["produced_by_task"],
        aliases:          Array(fm["aliases"]),
        frontmatter:      fm,
        body:             parsed.body,
        content_hash:     parsed.content_hash,
        embedding:        Embeddings.embed("#{parsed.title}\n#{parsed.body}"),
        indexed_at:       Time.current
      )
      note.save!
      @stats[:notes_embedded] += 1
      @stats[:notes_upserted] += 1

      # 링크 재구성(해석은 이후 패스)
      note.outgoing_links.delete_all
      parsed.links.each do |l|
        note.outgoing_links.create!(
          target_text: l.target_text, display_text: l.display_text,
          is_proposal: l.is_proposal, resolved: false
        )
        @stats[:links] += 1
      end
    end
  end

  # ── inbox → raw_items (임베딩 없음) ─────────────────────────
  def upsert_raws
    md_files("inbox").each do |abs|
      path = rel(abs)
      parsed = VaultParser.parse_file(abs)
      fm = parsed.frontmatter
      item = RawItem.find_or_initialize_by(path: path)
      next if item.persisted? && item.content_hash == parsed.content_hash

      item.assign_attributes(
        title: parsed.title, source_type: fm["source_type"], source_key: fm["source_key"],
        captured_at: fm["captured_at"], trust_tier: fm["trust_tier"], origin: fm["origin"],
        body: parsed.body, content_hash: parsed.content_hash, indexed_at: Time.current
      )
      item.save!
      @stats[:raws] += 1
    end
  end

  # ── 링크 해석: canonical(노트) → 볼트 전체 별칭(범위 밖) 순 ──
  def resolve_links
    note_map = {}   # key → note_id
    Note.find_each do |n|
      ([n.slug, n.title] + Array(n.aliases)).compact.each { |k| note_map[k] ||= n.id }
    end
    external = external_keys  # 볼트 룰북(CLAUDE.md)·템플릿 등 범위 밖 실존 타깃

    NoteLink.find_each do |link|
      key = link.target_text
      if (nid = note_map[key])
        link.update!(target_note_id: nid, resolved: true); @stats[:resolved] += 1
      elsif external.include?(key)
        link.update!(target_note_id: nil, resolved: true); @stats[:external] += 1
      else
        link.update!(resolved: false)
        @stats[:broken] += 1 unless link.is_proposal
      end
    end
  end

  # canonical/inbox 밖의 .md(루트·output-template·Rules·.claude 등)의 slug+aliases
  def external_keys
    keys = Set.new
    Dir.glob(@vault.join("**", "*.md")).each do |abs|
      next if skip?(abs)
      r = rel(abs)
      next if r.start_with?("canonical/", "inbox/")
      keys << File.basename(r, ".md")
      fm, = VaultParser.split_frontmatter(File.read(abs))
      Array(fm["aliases"]).each { |a| keys << a }
    end
    keys
  end

  # ── raw_items 상태: canonical의 source 가 가리키면 ingested ──
  def update_raw_status
    RawItem.find_each do |item|
      notes = Note.where("frontmatter->>'source' = ?", item.path)
      if notes.exists?
        item.update!(status: "ingested", ingested_note_ids: notes.pluck(:id))
      else
        item.update!(status: "captured", ingested_note_ids: [])
      end
    end
  end
end
