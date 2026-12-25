class CreateRecordings < ActiveRecord::Migration[8.1]
  def change
    create_table :recordings do |t|
      # 下の (user_id, created_at) の先頭列が user_id なので、単独のインデックスは作らない
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :title, null: false, limit: 100
      t.date :recorded_on

      # アップロードされたファイルの情報（音声そのものは DB に保存しない）
      t.string :original_filename, null: false, limit: 255
      t.string :content_type, null: false, limit: 100
      t.bigint :byte_size, null: false
      t.decimal :duration_seconds, precision: 10, scale: 2

      # 処理の状態（値の意味は Recording の enum）
      t.integer :transcription_mode, null: false, default: 0
      t.integer :status, null: false, default: 0
      t.integer :chunks_count, null: false, default: 0
      t.integer :completed_chunks_count, null: false, default: 0
      t.string :error_code, limit: 50
      t.datetime :resume_at
      t.datetime :processing_started_at
      t.datetime :completed_at
      t.datetime :audio_purged_at

      # 文字起こしの結果
      t.text :transcript_text
      t.datetime :transcript_edited_at
      t.jsonb :speaker_names, null: false, default: {}

      t.timestamps
    end

    # 録音一覧（新しい順）
    add_index :recordings, %i[user_id created_at]
    # 止まった処理の検出（#30）
    add_index :recordings, %i[status updated_at]
    # 全文検索（#49）。gin_trgm_ops は pg_trgm の機能なので、EnablePgTrgm のあとに流す
    add_index :recordings, :title, using: :gin, opclass: :gin_trgm_ops, name: "index_recordings_on_title_trgm"
    add_index :recordings, :transcript_text, using: :gin, opclass: :gin_trgm_ops, name: "index_recordings_on_transcript_text_trgm"
  end
end
