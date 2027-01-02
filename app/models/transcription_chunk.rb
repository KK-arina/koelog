class TranscriptionChunk < ApplicationRecord
  belongs_to :recording

  # DB には数字で入る。番号は変えない（docs/er_diagram.md 2-5）
  enum :status, { pending: 0, processing: 1, completed: 2, failed: 3 }
  enum :engine, { groq: 0, gemini: 1 }

  # (recording_id, position) の重複は、画面から入力しないので DB の UNIQUE だけで止める
  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :start_seconds, numericality: { greater_than_or_equal_to: 0 }
  validates :duration_seconds, numericality: { greater_than: 0 }

  # ちょうど time のものも含める（利用量を少なく数えないため）
  scope :transcribed_since, ->(time) { where(transcribed_at: time..) }

  # time 以降に Groq で文字起こしした秒数（BigDecimal。なければ 0）。
  # 録音を削除するとチャンクも消えるので、実際より少ないことがある。足りないときは 429 で待つ（#20）
  def self.groq_usage_seconds_since(time)
    groq.transcribed_since(time).sum(:duration_seconds)
  end

  # 文字起こしに使うクライアント。Gemini は #40 で足す
  def client
    { "groq" => GroqTranscriptionClient }.fetch(engine)
  end

  # 文字起こしの結果を保存し、録音の完了した数を1つ増やす（#20）。
  # 間で止まって数が合わなくならないよう、1つのトランザクションにする。もう終わっていれば、何もしない
  def save_result!(result)
    with_lock do
      unless completed?
        update!(status: :completed, text: result.fetch(:text), segments: shift_to_recording(result.fetch(:segments)),
                asr_model: result.fetch(:model), transcribed_at: Time.current)
        # touch：updated_at も変える（中断の検出 #30 が、進んでいる録音を止まったとみなさないように）
        Recording.update_counters(recording_id, completed_chunks_count: 1, touch: true)
      end
    end
  end

  # 失敗にして、録音も同じ理由で失敗にする（#20）。録音がもう処理中でなければ、録音の理由は書き換えない
  def mark_as_failed!(code)
    update!(status: :failed, error_code: code)
    Recording.transcribing.find_by(id: recording_id)&.mark_as_failed!(code)
  end

  private

  # 時刻を、チャンクの中の秒数から、録音全体での秒数に変える
  def shift_to_recording(segments)
    offset = start_seconds.to_f
    segments.map { |segment| segment.merge(start: (segment[:start] + offset).round(2), end: (segment[:end] + offset).round(2)) }
  end
end
