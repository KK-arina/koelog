# チャンク1つを文字起こしし、終わったら次のチャンクのジョブを入れる（#20）。
# 1つずつ順番に進めるので、無料枠の上限（429）で待つのも1つだけになる。
# 途中でプロセスが止まると、GoodJob が最初からやり直すので、2回動いても困らないようにする
class TranscribeChunkJob < ApplicationJob
  include GoodJob::ActiveJobExtensions::Concurrency

  # 別の録音と重なっても、同時に動くのは1つだけにする（Groq の無料枠と、サーバーの CPU・メモリを守るため）
  good_job_concurrency_rule(label: "transcribe_chunk", apply_label: true, perform_limit: 1)
  # 順番待ちの間隔。既定では回数とともに延びていくので、10秒に固定する
  retry_on GoodJob::ActiveJobExtensions::Concurrency::ConcurrencyExceededError, wait: 10.seconds, jitter: 0, attempts: :unlimited

  # もう一度送れば通るかもしれない失敗は、間をあけて5回まで送る（待ち時間は合わせて約6分）
  retry_on GroqTranscriptionClient::Retryable, wait: :polynomially_longer, attempts: 5 do |job, _error|
    TranscriptionChunk.find_by(id: job.arguments.first)&.mark_as_failed!("api_error")
  end

  def perform(chunk_id)
    chunk = TranscriptionChunk.find(chunk_id)
    # 失敗した録音の理由を書き換えないように、次のジョブも入れずに終わる
    return unless chunk.recording.transcribing?

    transcribe_and_continue(chunk)
  end

  private

  def transcribe_and_continue(chunk)
    # 保存のあと、次を入れる前に止まったときは、もう送らずに次へ進む
    transcribe(chunk) unless chunk.completed?
    enqueue_next(chunk)
  rescue GroqTranscriptionClient::RateLimited => e
    postpone(chunk, e.retry_after)
  rescue GroqTranscriptionClient::Retryable
    # やり直しは、上の retry_on が受け持つ
    raise
  rescue GroqTranscriptionClient::Fatal
    chunk.mark_as_failed!("api_error")
  rescue AudioSplitter::SourceMissing
    chunk.mark_as_failed!("interrupted")
  rescue AudioSplitter::ExtractFailed
    chunk.mark_as_failed!("ffmpeg_failed")
  rescue StandardError
    # GoodJob は、例外で終わったジョブをやり直さない。処理中のまま残さず、例外はログに残るようにもう一度出す
    chunk.mark_as_failed!("unknown")
    raise
  end

  # 切り出しと送信はトランザクションの外で行い、保存だけを save_result! のトランザクションで行う
  def transcribe(chunk)
    start(chunk)
    chunk.save_result!(AudioSplitter.extract(chunk) { |path| send_to_api(chunk, path) })
    Rails.logger.info("#{label(chunk)}：#{chunk.asr_model} で文字起こししました")
  end

  # updated_at も変え、中断の検出（#30）が、やり直している録音を止まったとみなさないようにする
  def start(chunk)
    chunk.recording.update!(resume_at: nil, updated_at: Time.current)
    chunk.update!(status: :processing)
  end

  # 先に書いたモデルから送り、上限なら次のモデルに送る。どれも上限なら、いちばん短い待ち時間の例外を出す
  def send_to_api(chunk, path)
    limits = []
    chunk.client.models.each do |model|
      chunk.increment!(:attempts)
      return chunk.client.transcribe(path, model:)
    rescue GroqTranscriptionClient::RateLimited => e
      Rails.logger.warn("#{label(chunk)}：#{model} は上限（#{e.retry_after}秒待ち）")
      limits << e
    end
    raise limits.min_by(&:retry_after)
  end

  def postpone(chunk, seconds)
    chunk.update!(status: :pending)
    chunk.recording.update!(resume_at: seconds.seconds.from_now)
    retry_job(wait: seconds)
  end

  def enqueue_next(chunk)
    following = chunk.recording.transcription_chunks.find_by(position: chunk.position + 1)
    self.class.perform_later(following.id) if following
  end

  def label(chunk) = "録音 #{chunk.recording_id} のチャンク #{chunk.position}"
end
