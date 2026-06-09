class Note < ApplicationRecord
  has_neighbors :embedding

  has_many :outgoing_links, class_name: "NoteLink",
           foreign_key: :source_note_id, dependent: :destroy, inverse_of: :source_note
  has_many :backlinks, class_name: "NoteLink",
           foreign_key: :target_note_id, dependent: :nullify, inverse_of: :target_note

  AREAS   = %w[전략-인사이트 콘텐츠-아이디어 방법론-노하우 학습-이론].freeze
  ORIGINS = %w[external internal].freeze

  validates :path, presence: true, uniqueness: true
  validates :slug, presence: true
  validates :area,   inclusion: { in: AREAS },   allow_nil: true
  validates :origin, inclusion: { in: ORIGINS }, allow_nil: true

  # 끊긴 링크: 해석 실패 & 제안 아님
  def broken_links
    outgoing_links.where(resolved: false, is_proposal: false)
  end
end
