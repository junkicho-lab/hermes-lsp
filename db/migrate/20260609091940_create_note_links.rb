class CreateNoteLinks < ActiveRecord::Migration[8.1]
  def change
    create_table :note_links do |t|
      t.references :source_note, null: false, foreign_key: { to_table: :notes }
      t.references :target_note, null: true,  foreign_key: { to_table: :notes }
      t.string  :target_text, null: false   # [[...]] 내부(| 앞), 정규화
      t.string  :display_text                # | 뒤 표시명
      t.boolean :is_proposal, null: false, default: false
      t.boolean :resolved,    null: false, default: false
      t.timestamps
    end

    add_index :note_links, :target_text
    add_index :note_links, :resolved
  end
end
