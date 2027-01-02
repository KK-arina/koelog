require "test_helper"

# チャンク1つの文字起こし（#20）。Groq の返事は WebMock で作り、切り出しは本物の ffmpeg で行う。
# 同時実行の制限は、テスト用のアダプターでは働かないので、設定だけを見る
class TranscribeChunkJobTest < ActiveJob::TestCase
  V3 = "whisper-large-v3"
  TURBO = "whisper-large-v3-turbo"

  setup do
    # 手元の .env の値が混ざらないようにする
    @original_env = ENV.to_h.slice("GROQ_API_KEY", "GROQ_MODELS")
    ENV.update("GROQ_API_KEY" => "test-himitsu-key")
    ENV.delete("GROQ_MODELS")

    @log = StringIO.new
    @original_logger = Rails.logger
    Rails.logger = ActiveSupport::Logger.new(@log)

    @recording = create_recording
    @first, @last = @recording.transcription_chunks.to_a
  end

  teardown do
    Rails.logger = @original_logger
    %w[GROQ_API_KEY GROQ_MODELS].each { |name| ENV[name] = @original_env[name] }
    FileUtils.rm_rf(Rails.configuration.x.tmp_audio_root)
  end

  # 1秒の音声を、0.5秒ずつの2つに分けた録音。30分以上前に更新されたことにする
  def create_recording
    recording = users(:mahi).recordings.create!(title: "himitsu の会議", original_filename: "himitsu.MP3", content_type: "audio/mpeg", byte_size: 17_155,
                                                duration_seconds: 1, status: :transcribing, chunks_count: 2)
    recording.transcription_chunks.create!([ { position: 0, start_seconds: 0, duration_seconds: 0.5 }, { position: 1, start_seconds: 0.5, duration_seconds: 0.5 } ])
    FileUtils.mkdir_p(recording.tmp_audio_dir)
    FileUtils.cp(file_fixture("short.mp3"), recording.tmp_audio_dir.join("original.mp3"))
    recording.update_columns(updated_at: 1.hour.ago)
    recording
  end

  # model に送ったときの返事を決める。続けて書いた返事は、送るたびに順番に使われる
  def stub_groq(model, *responses)
    stub_request(:post, GroqTranscriptionClient::URL).with { |request| sent_model(request) == model }.to_return(*responses)
  end

  def sent_model(request) = request.body.b[/name="model".*?\r\n\r\n(.+?)\r\n/m, 1]

  def success
    { status: 200, body: { text: "himitsu の話です。", segments: [ { start: 0.0, end: 0.25, text: "himitsu の" }, { start: 0.25, end: 0.5, text: "話です。" } ] }.to_json }
  end

  def rate_limited(seconds) = { status: 429, body: "himitsu", headers: { "retry-after" => seconds.to_s } }

  def perform(chunk = @first) = TranscribeChunkJob.perform_now(chunk.id)

  # 録音とチャンクが失敗になり、音声が消え、次のジョブが入っていないこと
  def assert_failed(error_code)
    @recording.reload
    assert @recording.failed?, "録音が失敗になっていません（#{@recording.status}）"
    assert_equal error_code, @recording.error_code
    assert_not @recording.tmp_audio_dir.exist?
    assert @first.reload.failed?, "チャンクが失敗になっていません（#{@first.status}）"
    assert_equal error_code, @first.error_code
    assert_no_enqueued_jobs
  end

  # --- 正常系 ---

  test "結果を保存して数を1つ増やし、次のチャンクのジョブを1つだけ入れる" do
    # 送っている間に時間がたったことにする（保存のときにも updated_at が変わるかを見るため）
    stub_groq(V3, ->(_request) { @recording.update_columns(updated_at: 1.hour.ago) && success })
    freeze_time do
      perform
      assert_equal Time.current, @first.reload.transcribed_at
      # 中断の検出（#30）が、進んでいる録音を止まったとみなさないように
      assert_equal Time.current, @recording.reload.updated_at
    end

    assert @first.completed?
    assert_equal [ "himitsu の話です。", V3, "groq", 1 ], [ @first.text, @first.asr_model, @first.engine, @first.attempts ]
    assert_equal 1, @recording.completed_chunks_count
    assert_enqueued_jobs 1
    assert_enqueued_with(job: TranscribeChunkJob, args: [ @last.id ])
    # 切り出した音声は消し、元の音声は次のチャンクのために残す
    assert_equal %w[original.mp3], @recording.tmp_audio_dir.children.map { |path| path.basename.to_s }
  end

  test "発言の時刻は、録音全体での秒数にして保存する" do
    stub_groq(V3, success)
    perform(@last)
    assert_equal [ { "start" => 0.5, "end" => 0.75, "text" => "himitsu の" }, { "start" => 0.75, "end" => 1.0, "text" => "話です。" } ], @last.reload.segments
  end

  test "最後のチャンクなら、次のジョブを入れない" do
    stub_groq(V3, success)
    perform(@last)
    assert @last.reload.completed?
    assert_no_enqueued_jobs
  end

  # --- 何もしないで終わる ---

  test "もう終わったチャンクは送らず、次のジョブだけを入れる" do
    @first.update!(status: :completed)
    perform
    assert_not_requested :post, GroqTranscriptionClient::URL
    assert_equal 0, @recording.reload.completed_chunks_count
    assert_enqueued_with(job: TranscribeChunkJob, args: [ @last.id ])
  end

  test "文字起こし中でない録音なら、送らず、次のジョブも入れない" do
    %i[uploaded splitting completed failed].each do |status|
      @recording.update!(status:)
      assert_no_changes(-> { [ @recording.reload.attributes, @first.reload.attributes ] }, status.to_s) { perform }
    end
    assert_not_requested :post, GroqTranscriptionClient::URL
    assert_no_enqueued_jobs
  end

  test "削除されたチャンクなら、静かに終わる" do
    assert_nothing_raised { TranscribeChunkJob.perform_now(0) }
  end

  test "送っている間に録音が削除されたら、静かに終わる" do
    stub_groq(V3, ->(_request) { Recording.find(@recording.id).destroy! && success })
    assert_nothing_raised { perform }
    assert_requested :post, GroqTranscriptionClient::URL, times: 1
    assert_no_enqueued_jobs
  end

  test "送っている間に、ほかのジョブが同じチャンクを終えていたら、二重に数えない" do
    stub_groq(V3, lambda { |_request|
      TranscriptionChunk.find(@first.id).update!(status: :completed, text: "先に終わった結果")
      success
    })
    perform
    assert_requested :post, GroqTranscriptionClient::URL, times: 1
    assert_equal "先に終わった結果", @first.reload.text
    assert_equal 0, @recording.reload.completed_chunks_count
  end

  # --- 429（無料枠の上限） ---

  test "429 なら、もう片方のモデルに送る" do
    stub_groq(V3, rate_limited(30))
    stub_groq(TURBO, success)
    perform
    assert @first.reload.completed?
    assert_equal [ TURBO, 2 ], [ @first.asr_model, @first.attempts ]
    assert_nil @recording.reload.resume_at
    assert_match(/録音 #{@recording.id} のチャンク 0：#{V3} は上限（30秒待ち）/, @log.string)
  end

  test "どちらも 429 なら、短いほうの秒数だけ待ち、再開したら再開予定を消す" do
    stub_groq(V3, rate_limited(90), success)
    stub_groq(TURBO, rate_limited(40))
    freeze_time do
      perform
      assert_equal 40.seconds.from_now, @recording.reload.resume_at
      assert_enqueued_jobs 1
      assert_enqueued_with(job: TranscribeChunkJob, args: [ @first.id ], at: 40.seconds.from_now)
    end
    assert @recording.transcribing?
    assert @first.reload.pending?
    assert_equal 0, @recording.completed_chunks_count

    perform
    assert @first.reload.completed?
    assert_equal 3, @first.attempts
    assert_nil @recording.reload.resume_at
  end

  # --- そのほかの失敗 ---

  test "5xx なら4回までやり直し、5回目も駄目なら失敗にする" do
    stub_groq(V3, { status: 503, body: "himitsu" })
    freeze_time do
      perform
      # 1回目のやり直しは、3秒ほどあと。送る前に、録音の updated_at も変える（中断の検出 #30 のため）
      assert_enqueued_jobs 1
      assert_enqueued_with(job: TranscribeChunkJob, args: [ @first.id ], at: ->(time) { (time - Time.current).between?(3, 4) })
      assert_equal Time.current, @recording.reload.updated_at
    end
    assert @recording.transcribing?
    assert @first.reload.processing?

    4.times { perform_enqueued_jobs }
    assert_requested :post, GroqTranscriptionClient::URL, times: 5
    assert_equal 5, @first.reload.attempts
    assert_failed("api_error")
  end

  test "やり直して通れば、そのまま続ける" do
    stub_groq(V3, { status: 503 }, success)
    perform
    perform_enqueued_jobs
    assert @first.reload.completed?
    assert_equal 2, @first.attempts
  end

  test "やり直しても通らないエラーなら、すぐに失敗にする" do
    stub_groq(V3, { status: 401, body: "himitsu" })
    perform
    assert_requested :post, GroqTranscriptionClient::URL, times: 1
    assert_failed("api_error")
  end

  test "最後のやり直しの間に録音が削除されたら、静かに終わる" do
    stub_groq(V3, *Array.new(4) { { status: 503 } }, ->(_request) { Recording.find(@recording.id).destroy! && { status: 503 } })
    perform
    assert_nothing_raised { 4.times { perform_enqueued_jobs } }
    assert_requested :post, GroqTranscriptionClient::URL, times: 5
    assert_no_enqueued_jobs
  end

  test "送っている間に録音が失敗になっていたら、その理由を書き換えない" do
    stub_groq(V3, ->(_request) { Recording.find(@recording.id).mark_as_failed!("interrupted") && { status: 401 } })
    perform
    assert_requested :post, GroqTranscriptionClient::URL, times: 1
    assert @first.reload.failed?
    assert_equal "interrupted", @recording.reload.error_code
  end

  test "元の音声が消えていたら、中断の失敗にする" do
    FileUtils.rm_rf(@recording.tmp_audio_dir)
    perform
    assert_failed("interrupted")
  end

  test "切り出せなければ、変換の失敗にする" do
    @recording.tmp_audio_dir.join("original.mp3").write("こわれた音声")
    perform
    assert_failed("ffmpeg_failed")
  end

  test "想定外の例外なら、失敗にして、ログに残るように例外をもう一度出す" do
    ENV.delete("GROQ_API_KEY")
    assert_raises(KeyError) { perform }
    assert_failed("unknown")
  end

  # --- 設定とログ ---

  test "同時に動くのは1つだけにし、順番待ちは10秒ごとに確かめる" do
    assert_equal([ [ "transcribe_chunk", 1 ] ], TranscribeChunkJob.good_job_concurrency_rules.map { |rule| [ rule.label, rule.perform_limit ] })
    assert_equal [ "transcribe_chunk" ], TranscribeChunkJob.new(@first.id).tap(&:enqueue).good_job_labels

    clear_enqueued_jobs
    freeze_time do
      TranscribeChunkJob.new(@first.id).rescue_with_handler(GoodJob::ActiveJobExtensions::Concurrency::ConcurrencyExceededError.new)
      assert_enqueued_with(job: TranscribeChunkJob, args: [ @first.id ], at: 10.seconds.from_now)
    end
  end

  test "ログには番号とモデル名だけを残し、文章・タイトル・ファイル名を出さない" do
    stub_groq(V3, { status: 503, body: "himitsu" }, success)
    2.times { perform }
    assert_match(/録音 #{@recording.id} のチャンク 0：#{V3} で文字起こししました/, @log.string)
    assert_not_includes @log.string, "himitsu"
  end
end
