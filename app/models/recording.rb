class Recording < ApplicationRecord
  belongs_to :user
  has_many :transcription_chunks, -> { order(:position) }, dependent: :delete_all

  # DB には数字で入る。番号は変えない（docs/er_diagram.md 2-4）
  enum :status, { uploaded: 0, splitting: 1, transcribing: 2, completed: 3, failed: 4 }
  enum :transcription_mode, { standard: 0, speaker: 1 }

  validates :title, presence: true, length: { maximum: 100 }
  # アップロードの画面から作るときだけ調べる（#14）。文言は「音声ファイルを選んでください」
  validates :original_filename, presence: true, on: :upload

  # 録音一覧（#13）：新しい順。同じ時刻なら id の大きい順。全文は長い（8時間で約18万文字）ので読み込まない
  scope :for_list, -> { select(column_names - Array("transcript_text")).order(created_at: :desc, id: :desc) }

  # DB の削除が確定してから消す（取り消されたときに、音声だけ消えてしまわないように）
  after_destroy_commit :purge_tmp_audio!

  # 進捗バーの %（小数は切り捨て）。チャンクを作る前は 0 で割らないように 0 を返す
  def progress_percentage
    return 100 if completed?
    return 0 if chunks_count.zero?

    (completed_chunks_count * 100 / chunks_count).clamp(0, 100)
  end

  # 失敗の理由（日本語）。文言は config/locales/ja.yml に置く
  def error_message
    return if error_code.blank?

    I18n.t(error_code, scope: "recordings.error_messages", default: :unknown)
  end

  # 送り終えた音声つきで保存する（#14）。upload が nil（選んでいない・途中・期限切れ）なら検証エラーになる。
  # ファイルの移動・長さの取得（#15）・ジョブを入れること（#19）は、保存が確定してから行う。
  # サーバー側の理由でできなければ、録音も残さない。音声が壊れていたときは、失敗の録音として残す
  def save_with_upload(upload)
    if upload&.complete?
      assign_attributes(original_filename: upload.filename, content_type: upload.content_type, byte_size: upload.byte_size)
    end
    return false unless save(context: :upload)

    begin
      upload.move_to(tmp_audio_dir)
      detect_duration!
      TranscribeRecordingJob.perform_later(id) unless failed?
    rescue StandardError
      destroy!
      raise
    end
    true
  end

  # アップロードされた音声を、文字起こしが終わるまで置くフォルダ。
  # id がないと、全部の録音が入った親フォルダを指してしまうので、例外にする
  def tmp_audio_dir
    raise "保存前の録音には一時フォルダがありません" if id.nil?

    Rails.configuration.x.tmp_audio_root.join(id.to_s)
  end

  # 一時音声のファイル（original.mp3 か original.wav）。消えていれば nil
  def tmp_audio_path
    tmp_audio_dir.glob("original.*").first
  end

  # 一時音声をフォルダごと消し、サーバーに音声がないと確かめた最初の日時を記録する。
  # フォルダがなくても落ちない（Render の再起動で先に消えていることがある）
  def purge_tmp_audio!
    return if id.nil?

    FileUtils.rm_rf(tmp_audio_dir)
    # rm_rf は消せなくても黙って終わるので、自分で確かめる
    raise "録音 #{id} の一時音声を消せませんでした" if tmp_audio_dir.exist?

    # update_columns：検証で止まらず、updated_at（中断の検出 #30 で使う）も変えない
    update_columns(audio_purged_at: Time.current) if persisted? && audio_purged_at.nil?
  end

  # 失敗にして、理由（error_code）を保存し、一時音声を消す（#19）。
  # 先に失敗を保存する（音声を消せずに例外になっても、処理中のまま残らないように）
  def mark_as_failed!(code)
    update!(status: :failed, error_code: code)
    purge_tmp_audio!
  end

  private

  # 長さを調べて保存する。分からなければ壊れた音声とみなし、失敗にして音声を消す
  def detect_duration!
    seconds = AudioProbe.duration(tmp_audio_path)
    return update!(duration_seconds: seconds) if seconds

    mark_as_failed!("invalid_audio")
  end
end
