class CreateTranscriptionChunks < ActiveRecord::Migration[8.1]
  def change
    create_table :transcription_chunks do |t|
      # 下の (recording_id, position) の先頭列が recording_id なので、単独のインデックスは作らない
      t.references :recording, null: false, foreign_key: { on_delete: :cascade }, index: false

      # 録音のどこからどこまでか（秒は録音全体での位置）
      t.integer :position, null: false
      t.decimal :start_seconds, null: false, precision: 10, scale: 2
      t.decimal :duration_seconds, null: false, precision: 10, scale: 2

      # 処理の状態（値の意味は TranscriptionChunk の enum）
      t.integer :engine, null: false, default: 0
      t.integer :status, null: false, default: 0
      t.integer :attempts, null: false, default: 0
      t.string :error_code, limit: 50
      t.datetime :transcribed_at

      # 文字起こしの結果
      t.text :text
      t.jsonb :segments, null: false, default: []
      t.string :asr_model, limit: 50

      t.timestamps
    end

    # 同じ位置のチャンクを2つ作らない
    add_index :transcription_chunks, %i[recording_id position], unique: true
    # Groq の直近1時間・24時間の利用量の集計（#22）
    add_index :transcription_chunks, %i[engine transcribed_at]
  end
end
