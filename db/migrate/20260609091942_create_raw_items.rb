class CreateRawItems < ActiveRecord::Migration[8.1]
  def change
    create_table :raw_items do |t|
      t.string  :path, null: false
      t.string  :title
      t.string  :source_type
      t.string  :source_key
      t.datetime :captured_at
      t.integer :trust_tier
      t.string  :origin
      t.text    :body
      t.string  :content_hash
      t.string  :status, null: false, default: "captured" # captured | ingested
      t.bigint  :ingested_note_ids, array: true, default: []
      t.datetime :indexed_at
      t.timestamps
    end

    add_index :raw_items, :path, unique: true
    add_index :raw_items, :status
  end
end
