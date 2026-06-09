class NoteLink < ApplicationRecord
  belongs_to :source_note, class_name: "Note", inverse_of: :outgoing_links
  belongs_to :target_note, class_name: "Note", optional: true, inverse_of: :backlinks

  scope :broken, -> { where(resolved: false, is_proposal: false) }
end
