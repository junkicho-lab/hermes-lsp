require "yaml"
require "digest"

# MD 파일 1개 파싱: frontmatter / 본문 / 제목 / 위키링크 / content_hash
class VaultParser
  Result  = Struct.new(:frontmatter, :body, :title, :links, :content_hash, keyword_init: true)
  LinkRef = Struct.new(:target_text, :display_text, :is_proposal, keyword_init: true)

  def self.parse_file(abs_path)
    raw = File.read(abs_path)
    fm, body = split_frontmatter(raw)
    Result.new(
      frontmatter:  fm,
      body:         body,
      title:        extract_title(body, fm, abs_path),
      links:        extract_links(body),
      content_hash: Digest::SHA256.hexdigest(raw)
    )
  end

  def self.split_frontmatter(raw)
    if raw =~ /\A---\s*\n(.*?\n)---\s*\n?(.*)\z/m
      fm = YAML.safe_load($1, permitted_classes: [Date, Time], aliases: true) || {}
      [fm, $2]
    else
      [{}, raw]
    end
  rescue Psych::Exception
    [{}, raw]
  end

  def self.extract_title(body, fm, abs_path)
    if (m = body.match(/^\#\s+(.+)$/))
      m[1].strip
    elsif fm["title"]
      fm["title"].to_s
    else
      File.basename(abs_path, ".md")
    end
  end

  # 백틱 인라인코드·코드펜스 안의 [[..]]는 링크가 아니므로 제거 후 추출
  def self.extract_links(body)
    cleaned = body.gsub(/```.*?```/m, " ").gsub(/`[^`]*`/, " ")
    cleaned.scan(/\[\[([^\]]+)\]\]\s*(\(제안\))?/).map do |inner, proposal|
      target, display = inner.split("|", 2).map { |s| s&.strip }
      LinkRef.new(target_text: target, display_text: display, is_proposal: !proposal.nil?)
    end
  end
end
