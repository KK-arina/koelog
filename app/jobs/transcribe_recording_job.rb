# 録音をチャンクに分け、チャンクごとのジョブを入れる（#19）。
# 途中でプロセスが止まると、GoodJob が最初からやり直すので、2回動いても困らないようにする
class TranscribeRecordingJob < ApplicationJob
  def perform(recording_id)
    recording = Recording.find(recording_id)
    return unless recording.uploaded? || recording.splitting?
    # Render の再起動などで、待っている間に音声が消えることがある
    return recording.mark_as_failed!("interrupted") if recording.tmp_audio_path.nil?

    split_and_enqueue(recording)
  end

  private

  # ジョブを入れるのは、チャンクの保存が確定してから（トランザクションの外）。
  # まとめて1回で入れ、一部のチャンクだけが動くのを防ぐ
  def split_and_enqueue(recording)
    recording.update!(status: :splitting, processing_started_at: recording.processing_started_at || Time.current)
    chunks = AudioSplitter.create_chunks!(recording)
    recording.update!(status: :transcribing)
    ActiveJob.perform_all_later(chunks.map { |chunk| TranscribeChunkJob.new(chunk.id) })
  rescue StandardError
    # GoodJob は、例外で終わったジョブをやり直さない。処理中のまま残さず、例外はログに残るようにもう一度出す
    recording.mark_as_failed!("unknown")
    raise
  end
end
