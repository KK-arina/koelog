require "test_helper"

class RecordingTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  # 一時音声を置くテストがあるので、毎回フォルダごと片付ける（テスト専用の場所。config/environments/test.rb）
  teardown { FileUtils.rm_rf(Rails.configuration.x.tmp_audio_root) }

  def build_recording(**attrs)
    Recording.new({ user: users(:mahi), title: "新しい録音", original_filename: "261225_0001.MP3",
                    content_type: "audio/mpeg", byte_size: 1_000 }.merge(attrs))
  end

  # 一時フォルダに、アップロードされた音声の代わりのファイルを置く
  def put_tmp_audio(recording)
    FileUtils.mkdir_p(recording.tmp_audio_dir)
    File.write(recording.tmp_audio_dir.join("original.mp3"), "dummy")
  end

  # --- 作成・検証 ---

  test "作った直後は、待機中・通常モードで、話者名は空" do
    recording = build_recording
    assert recording.save
    recording.reload
    assert recording.uploaded?
    assert recording.standard?
    assert_equal({}, recording.speaker_names)
  end

  test "title は必須" do
    recording = build_recording(title: "")
    assert_not recording.valid?
    assert_includes recording.errors.full_messages, "タイトルを入力してください"
  end

  test "title は100文字まで" do
    assert build_recording(title: "あ" * 100).valid?
    recording = build_recording(title: "あ" * 101)
    assert_not recording.valid?
    assert recording.errors.of_kind?(:title, :too_long)
  end

  # DB には数字で入るので、あとから番号がずれると、保存済みの録音の意味が変わってしまう
  test "status と transcription_mode の番号は設計書のとおり" do
    assert_equal({ "uploaded" => 0, "splitting" => 1, "transcribing" => 2, "completed" => 3, "failed" => 4 }, Recording.statuses)
    assert_equal({ "standard" => 0, "speaker" => 1 }, Recording.transcription_modes)
  end

  # --- progress_percentage ---

  test "progress_percentage は完了したチャンクの割合（小数は切り捨て）" do
    assert_equal 40, recordings(:processing).progress_percentage
    assert_equal 66, build_recording(status: :transcribing, chunks_count: 3, completed_chunks_count: 2).progress_percentage
  end

  test "progress_percentage は、チャンクがまだ0件なら 0" do
    assert_equal 0, build_recording.progress_percentage
  end

  test "progress_percentage は、完了なら 100・数がずれても 100 を超えない" do
    assert_equal 100, build_recording(status: :completed).progress_percentage
    assert_equal 100, build_recording(status: :transcribing, chunks_count: 3, completed_chunks_count: 4).progress_percentage
  end

  # --- error_message ---

  test "error_message は error_code を日本語にする" do
    {
      "invalid_audio" => "ファイルを読み込めませんでした",
      "ffmpeg_failed" => "音声の変換に失敗しました",
      "api_error" => "文字起こしサービスでエラーが続きました",
      "interrupted" => "処理が中断されました",
      "unknown" => "予期しないエラーが起きました"
    }.each do |code, message|
      assert_equal message, build_recording(error_code: code).error_message
    end
  end

  test "error_message は、error_code がなければ nil・知らない値なら共通の文" do
    assert_nil build_recording(error_code: nil).error_message
    assert_equal "予期しないエラーが起きました", build_recording(error_code: "new_code").error_message
  end

  # --- tmp_audio_dir ---

  test "tmp_audio_dir は録音の id のフォルダで、テストでは開発と別の場所になる" do
    recording = recordings(:meeting)
    assert_equal recording.id.to_s, recording.tmp_audio_dir.basename.to_s
    assert recording.tmp_audio_dir.to_s.start_with?(Rails.root.join("tmp/recordings_test/").to_s)
  end

  test "保存前の録音の tmp_audio_dir は例外にする（親フォルダを指さないため）" do
    error = assert_raises(RuntimeError) { build_recording.tmp_audio_dir }
    assert_match "保存前", error.message
  end

  # --- purge_tmp_audio! ---

  test "purge_tmp_audio! はフォルダを消して日時を記録し、updated_at は変えない" do
    recording = recordings(:meeting)
    put_tmp_audio(recording)
    freeze_time do
      assert_no_changes -> { recording.reload.updated_at } do
        recording.purge_tmp_audio!
      end
      assert_equal Time.current, recording.audio_purged_at
    end
    assert_not recording.tmp_audio_dir.exist?
  end

  test "purge_tmp_audio! は、フォルダがなくても落ちず、最初の日時を変えない" do
    recording = recordings(:meeting)
    recording.purge_tmp_audio!
    first_time = recording.reload.audio_purged_at
    assert_not_nil first_time

    travel 1.hour do
      recording.purge_tmp_audio!
      assert_equal first_time, recording.reload.audio_purged_at
    end
  end

  test "保存前の録音の purge_tmp_audio! は、ほかの録音の音声を消さない" do
    other = recordings(:processing)
    put_tmp_audio(other)
    build_recording.purge_tmp_audio!
    assert other.tmp_audio_dir.join("original.mp3").exist?
  end

  test "音声を移せなかったら、録音も残さず例外にする" do
    path = file_fixture("short.mp3")
    upload = AudioUpload.start(user: users(:mahi), filename: "a.mp3", byte_size: path.size)
    path.open("rb") { |io| upload.append(io, offset: 0, length: path.size) }
    # 録音のフォルダを置く場所に同じ名前のファイルを置き、移せない状態を作る
    root = Rails.configuration.x.tmp_audio_root
    FileUtils.rm_rf(root)
    FileUtils.mkdir_p(root.dirname)
    File.write(root, "")

    assert_no_difference -> { Recording.count } do
      assert_raises(SystemCallError) { users(:mahi).recordings.new(title: "移せない録音").save_with_upload(upload) }
    end
  ensure
    FileUtils.rm_rf(Rails.configuration.x.tmp_upload_root)
  end

  # --- 長さの取得（#15）---

  # bytes を送り終えた状態にする
  def uploaded(bytes)
    AudioUpload.start(user: users(:mahi), filename: "a.mp3", byte_size: bytes.bytesize).tap do |upload|
      upload.append(StringIO.new(bytes), offset: 0, length: bytes.bytesize)
    end
  end

  test "音声つきで保存すると、長さも保存し、文字起こしのジョブを入れる" do
    recording = users(:mahi).recordings.new(title: "1秒の録音")
    assert recording.save_with_upload(uploaded(file_fixture("short.mp3").binread))

    recording.reload
    assert_in_delta 1.0, recording.duration_seconds, 0.05
    assert recording.uploaded?
    assert recording.tmp_audio_path.exist?
    assert_enqueued_jobs 1
    assert_enqueued_with(job: TranscribeRecordingJob, args: [ recording.id ])
  ensure
    FileUtils.rm_rf(Rails.configuration.x.tmp_upload_root)
  end

  test "長さが分からない音声は、録音を失敗にして残し、音声は消し、ジョブは入れない" do
    recording = users(:mahi).recordings.new(title: "壊れた録音")
    assert recording.save_with_upload(uploaded(BROKEN_MP3))

    recording.reload
    assert recording.failed?
    assert_equal "invalid_audio", recording.error_code
    assert_nil recording.duration_seconds
    assert_not recording.tmp_audio_dir.exist?
    assert_not_nil recording.audio_purged_at
    assert_no_enqueued_jobs
  ensure
    FileUtils.rm_rf(Rails.configuration.x.tmp_upload_root)
  end

  test "ffprobe が入っていなければ、録音も音声も残さず例外にする" do
    upload = uploaded(file_fixture("short.mp3").binread)
    assert_no_difference -> { Recording.count } do
      with_ffprobe(nil) do
        assert_raises(RuntimeError) { users(:mahi).recordings.new(title: "調べられない録音").save_with_upload(upload) }
      end
    end
    assert_empty Rails.configuration.x.tmp_audio_root.glob("*")
  ensure
    FileUtils.rm_rf(Rails.configuration.x.tmp_upload_root)
  end

  test "文字起こしのジョブを入れられなければ、録音も音声も残さず例外にする" do
    upload = uploaded(file_fixture("short.mp3").binread)
    # アダプターは次のテストでも使われるので、終わったら必ず元に戻す
    adapter = queue_adapter
    adapter.define_singleton_method(:enqueue) { |_job| raise IOError, "入れられません" }
    begin
      assert_no_difference -> { Recording.count } do
        assert_raises(IOError) { users(:mahi).recordings.new(title: "ジョブのない録音").save_with_upload(upload) }
      end
    ensure
      adapter.singleton_class.remove_method(:enqueue)
    end
    assert_empty Rails.configuration.x.tmp_audio_root.glob("*")
  ensure
    FileUtils.rm_rf(Rails.configuration.x.tmp_upload_root)
  end

  test "フォルダを消せなかったら例外にし、日時を記録しない" do
    recording = recordings(:meeting)
    put_tmp_audio(recording)
    # 親フォルダを書き込み禁止にして、消せない状態を作る
    root = Rails.configuration.x.tmp_audio_root
    File.chmod(0o555, root)
    begin
      error = assert_raises(RuntimeError) { recording.purge_tmp_audio! }
      assert_match "消せませんでした", error.message
    ensure
      File.chmod(0o755, root)
    end
    assert_nil recording.reload.audio_purged_at
  end

  # --- 削除 ---

  test "録音を削除すると、一時音声も消える" do
    recording = recordings(:processing)
    put_tmp_audio(recording)
    recording.destroy
    assert_not recording.tmp_audio_dir.exist?
  end

  test "削除が取り消されたら、一時音声は残る" do
    recording = recordings(:processing)
    put_tmp_audio(recording)
    Recording.transaction(requires_new: true) do
      recording.destroy
      raise ActiveRecord::Rollback
    end
    assert Recording.exists?(recording.id)
    assert recording.tmp_audio_dir.exist?
  end

  test "ユーザーを削除すると、録音と一時音声も消える" do
    recording = recordings(:processing)
    put_tmp_audio(recording)
    assert_difference("Recording.count", -2) { users(:mahi).destroy }
    assert_not recording.tmp_audio_dir.exist?
  end

  # --- 全文検索の準備（#49）---

  # DB の文字の設定（LC_CTYPE）が C だと、エラーは出ないまま空になり、日本語の検索でインデックスが効かない
  test "pg_trgm が日本語を3文字ずつに分けられる" do
    assert_not_equal "{}", Recording.connection.select_value("SELECT show_trgm('見積もり')")
  end
end
