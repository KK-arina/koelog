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
end
