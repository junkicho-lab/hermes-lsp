class LspController < ApplicationController
  DUP_THRESHOLD = Float(ENV.fetch("DUP_THRESHOLD", 0.80)) # 코사인 유사도 임계(중복 후보)

  # POST /completion  { text:, area?, limit?, exclude? }
  # [[ 입력 시 의미적으로 관련된 노트 제안
  def completion
    text = params[:text].to_s
    return render(json: { items: [] }) if text.strip.empty?

    scope = Note.nearest_neighbors(:embedding, Embeddings.embed(text), distance: "cosine")
    scope = scope.where(area: params[:area])         if params[:area].present?
    scope = scope.where.not(slug: params[:exclude])  if params[:exclude].present?
    render json: { items: scope.first((params[:limit] || 8).to_i).map { |n| item(n) } }
  end

  # POST /diagnostics  { path? | (text? + slug?) }
  # 끊긴 링크 + 중복 가능 노트
  def diagnostics
    diags = []
    note = (Note.find_by(path: params[:path]) if params[:path].present?)
    note ||= (Note.find_by(slug: params[:slug]) if params[:slug].present?)

    if note
      note.broken_links.find_each do |l|
        diags << { severity: "warning", code: "broken-link",
                   message: "끊긴 링크: [[#{l.target_text}]]", target: l.target_text }
      end
      emb = note.embedding
      self_slug = note.slug
    elsif params[:text].present?
      emb = Embeddings.embed(params[:text])
      self_slug = params[:slug]
    end

    if emb
      dups = Note.nearest_neighbors(:embedding, emb, distance: "cosine")
      dups = dups.where.not(slug: self_slug) if self_slug
      dups.first(5).each do |n|
        sim = (1 - n.neighbor_distance).round(3)
        next if sim < DUP_THRESHOLD
        diags << { severity: "info", code: "possible-duplicate",
                   message: "중복 가능: #{n.title} (유사도 #{sim})", slug: n.slug, score: sim }
      end
    end
    render json: { diagnostics: diags }
  end

  # GET /references?slug=  백링크 + 의미적 이웃
  def references
    note = Note.find_by(slug: params[:slug])
    return render(json: { error: "not found" }, status: :not_found) unless note

    backlinks = note.backlinks.includes(:source_note).map do |l|
      { slug: l.source_note.slug, title: l.source_note.title }
    end
    related = Note.nearest_neighbors(:embedding, note.embedding, distance: "cosine")
                  .where.not(slug: note.slug).first(5).map { |n| item(n) }
    render json: { backlinks: backlinks, related: related }
  end

  # GET /search?q=  의미 검색
  def search
    q = params[:q].to_s
    return render(json: { items: [] }) if q.strip.empty?
    items = Note.nearest_neighbors(:embedding, Embeddings.embed(q), distance: "cosine")
                .first((params[:limit] || 10).to_i).map { |n| item(n) }
    render json: { items: items }
  end

  def health
    render json: { ok: true, notes: Note.count, links: NoteLink.count, raw_items: RawItem.count }
  end

  private

  def item(n)
    h = { slug: n.slug, title: n.title, area: n.area, path: n.path }
    if n.respond_to?(:neighbor_distance) && n.neighbor_distance
      h[:score] = (1 - n.neighbor_distance).round(3)
    end
    h
  end
end
