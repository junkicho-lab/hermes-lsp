class CreateNotes < ActiveRecord::Migration[8.1]
  EMBEDDING_DIM = Integer(ENV.fetch("EMBEDDING_DIM", 384))

  def change
    create_table :notes do |t|
      t.string  :path, null: false
      t.string  :slug, null: false
      t.string  :title
      t.string  :area
      t.integer :trust_tier
      t.string  :origin
      t.string  :source_type
      t.string  :source_key
      t.datetime :captured_at
      t.datetime :produced_at
      t.string  :agent
      t.string  :model
      t.string  :session
      t.text    :produced_by_task
      t.string  :aliases, array: true, default: []
      t.jsonb   :frontmatter, null: false, default: {}
      t.text    :body
      t.string  :content_hash
      t.vector  :embedding, limit: EMBEDDING_DIM
      t.datetime :indexed_at
      t.timestamps
    end

    add_index :notes, :path, unique: true
    add_index :notes, :slug
    add_index :notes, :area
    add_index :notes, :content_hash
    # 의미 검색(코사인) — HNSW ANN
    add_index :notes, :embedding, using: :hnsw, opclass: :vector_cosine_ops

    # FTS: title + body 생성 tsvector (simple config) + GIN
    execute <<~SQL
      ALTER TABLE notes ADD COLUMN tsv tsvector
        GENERATED ALWAYS AS (
          to_tsvector('simple', coalesce(title,'') || ' ' || coalesce(body,''))
        ) STORED;
    SQL
    add_index :notes, :tsv, using: :gin
  end
end
