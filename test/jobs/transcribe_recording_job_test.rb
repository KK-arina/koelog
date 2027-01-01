require "test_helper"

class TranscribeRecordingJobTest < ActiveJob::TestCase
  teardown { FileUtils.rm_rf(Rails.configuration.x.tmp_audio_root) }

  # アップロードが終わった直後の録音（25分）。音声は中身を読まないので、代わりのファイルを置く
  def create_recording(audio: true, **attrs)
    recording = users(:mahi).recordings.create!({ title: "25分の録音", original_filename: "270101_0001.MP3", content_type: "audio/mpeg",
                                                  byte_size: 1_000, duration_seconds: 1500.03 }.merge(attrs))
    if audio
      FileUtils.mkdir_p(recording.tmp_audio_dir)
      File.write(recording.tmp_audio_dir.join("original.mp3"), "dummy")
    end
    recording
  end

  # 失敗になり、音声が消え、チャンクのジョブが入っていないこと
  def assert_failed(recording, error_code)
    recording.reload
    assert recording.failed?, "失敗になっていません（#{recording.status}）"
    assert_equal error_code, recording.error_code
    assert_not recording.tmp_audio_dir.exist?
    assert_not_nil recording.audio_purged_at
    assert_no_enqueued_jobs
  end

  # まとめて入れる処理を、ブロックの中だけ差し替える。アダプターは次のテストでも使われるので、必ず元に戻す
  def with_enqueue_all(replacement)
    adapter = queue_adapter
    adapter.define_singleton_method(:enqueue_all, &replacement)
    yield
  ensure
    adapter.singleton_class.remove_method(:enqueue_all)
  end

  test "チャンクを作り、文字起こし中にして、チャンクごとのジョブを順番に入れる" do
    recording = create_recording
    freeze_time do
      TranscribeRecordingJob.perform_now(recording.id)
      assert_equal Time.current, recording.reload.processing_started_at
    end

    assert recording.transcribing?
    assert_equal 3, recording.chunks_count
    assert_equal recording.transcription_chunks.ids, enqueued_jobs.map { |job| job.fetch("arguments").first }
    assert_enqueued_jobs 3, only: TranscribeChunkJob
    # 音声は、チャンクのジョブが切り出すまで残す
    assert recording.tmp_audio_path.exist?
  end

  # 1つずつ入れると、途中で止まったときに一部だけが動いてしまう
  test "チャンクのジョブは、まとめて1回で入れる" do
    sizes = []
    with_enqueue_all(->(jobs) { sizes << jobs.size }) do
      TranscribeRecordingJob.perform_now(create_recording.id)
    end

    assert_equal [ 3 ], sizes
  end

  test "変換中に止まった録音は、チャンクを二重に作らずに続きから進め、開始日時は変えない" do
    started_at = Time.zone.local(2027, 1, 1, 9)
    recording = create_recording(status: :splitting, processing_started_at: started_at)
    chunk_ids = AudioSplitter.create_chunks!(recording).map(&:id)
    TranscribeRecordingJob.perform_now(recording.id)

    assert recording.reload.transcribing?
    assert_equal started_at, recording.processing_started_at
    assert_equal chunk_ids, recording.transcription_chunks.ids
    assert_enqueued_jobs 3, only: TranscribeChunkJob
  end

  test "文字起こし中・完了・失敗の録音には、何もしない" do
    %i[transcribing completed failed].each do |status|
      recording = create_recording(status:)
      assert_no_changes -> { recording.reload.attributes } do
        TranscribeRecordingJob.perform_now(recording.id)
      end
      assert recording.tmp_audio_path.exist?
    end
    assert_no_enqueued_jobs
  end

  test "一時音声が消えていたら、中断の失敗にして、チャンクを作らない" do
    recording = create_recording(audio: false)
    TranscribeRecordingJob.perform_now(recording.id)

    assert_failed(recording, "interrupted")
    assert_empty recording.transcription_chunks
  end

  test "想定外の例外なら、失敗にして音声を消し、ログに残るように例外をもう一度出す" do
    # 長さが分からないと、AudioSplitter が ArgumentError を出す
    recording = create_recording(duration_seconds: nil)
    assert_raises(ArgumentError) { TranscribeRecordingJob.perform_now(recording.id) }

    assert_failed(recording, "unknown")
  end

  test "チャンクのジョブを入れられなかったら、失敗にする" do
    recording = create_recording
    with_enqueue_all(->(_jobs) { raise IOError, "入れられません" }) do
      assert_raises(IOError) { TranscribeRecordingJob.perform_now(recording.id) }
    end

    assert_failed(recording, "unknown")
  end

  test "削除された録音なら、静かに終わる" do
    assert_nothing_raised { TranscribeRecordingJob.perform_now(0) }
    assert_no_enqueued_jobs
  end
end
