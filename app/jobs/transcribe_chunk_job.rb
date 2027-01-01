# チャンク1つを文字起こしするジョブ。今は形だけで、Groq へ送る中身は #20 で作る
class TranscribeChunkJob < ApplicationJob
  def perform(chunk_id)
    TranscriptionChunk.find(chunk_id)
  end
end
