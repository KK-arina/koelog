require "test_helper"

class GroqTranscriptionClientTest < ActiveSupport::TestCase
  MODEL = "whisper-large-v3"
  API_KEY = "test-himitsu-key"
  # Groq の返事と同じ形。使わない項目（avg_logprob など）も入れておく
  SUCCESS = {
    text: " それでは始めます。よろしくお願いします。",
    segments: [
      { id: 0, start: 0.0, end: 2.4, text: " それでは始めます。", avg_logprob: -0.1, no_speech_prob: 0.01 },
      { id: 1, start: 2.4, end: 5.12, text: "よろしくお願いします。", avg_logprob: -0.2, no_speech_prob: 0.02 }
    ]
  }.freeze

  setup do
    # ログを文字として受け取り、中身を調べる
    @log = StringIO.new
    @original_logger = Rails.logger
    Rails.logger = ActiveSupport::Logger.new(@log)

    # 本物の音声でなくてよい（API は偽物なので）。ファイル名が送られないことも調べる
    @audio = Tempfile.new([ "himitsu_kaigi", ".mp3" ], binmode: true)
    @audio.write("ONSEI\xFF\x00".b)
    @audio.flush
  end

  teardown do
    Rails.logger = @original_logger
    @audio.close!
  end

  # 環境変数をブロックの中だけ書き換え、終わったら元に戻す（nil なら未設定にする）
  def with_env(name, value)
    original = ENV[name]
    ENV[name] = value
    yield
  ensure
    ENV[name] = original
  end

  def transcribe
    with_env("GROQ_API_KEY", API_KEY) { GroqTranscriptionClient.transcribe(@audio.path, model: MODEL) }
  end

  def stub_groq = stub_request(:post, GroqTranscriptionClient::URL)

  def stub_success(body = SUCCESS)
    stub_groq.to_return(status: 200, body: body.to_json, headers: { "Content-Type" => "application/json" })
  end

  # --- 正常系 ---

  test "全文・発言ごとの時刻・モデル名を返す" do
    stub_success
    assert_equal(
      {
        text: "それでは始めます。よろしくお願いします。",
        segments: [
          { start: 0.0, end: 2.4, text: "それでは始めます。" },
          { start: 2.4, end: 5.12, text: "よろしくお願いします。" }
        ],
        model: MODEL
      },
      transcribe
    )
  end

  test "返事にモデル名があれば、それを使う" do
    stub_success(SUCCESS.merge(model: "whisper-next"))
    assert_equal "whisper-next", transcribe[:model]
  end

  test "無音で何も聞き取れなくても、空の結果を返す" do
    [ { text: "", segments: [] }, { text: "", segments: nil }, { text: "" } ].each do |body|
      stub_success(body)
      assert_equal({ text: "", segments: [], model: MODEL }, transcribe, body.inspect)
    end
    assert_requested :post, GroqTranscriptionClient::URL, times: 3
  end

  test "音声・モデル・言語・形式だけを送り、元のファイル名は送らない" do
    sent = nil
    stub_success.with { |request| sent = request }
    transcribe

    assert sent, "送信されていません"
    assert_equal "Bearer #{API_KEY}", sent.headers.fetch("Authorization")
    body = sent.body.b
    assert_equal %w[file language model response_format], body.scan(/ name="([^"]+)"/).flatten.sort
    assert_match(/name="model"\r\n\r\nwhisper-large-v3\r\n/, body)
    assert_match(/name="language"\r\n\r\nja\r\n/, body)
    assert_match(/name="response_format"\r\n\r\nverbose_json\r\n/, body)
    assert_includes body, 'filename="audio.mp3"'
    assert_includes body, "ONSEI\xFF\x00".b
    assert_not_includes body, "himitsu"
  end

  # --- エラー ---

  test "429 は RateLimited にし、待つ秒数を持たせる" do
    { "7" => 7, "7.2" => 8, nil => 60, "0" => 60, "Thu, 31 Dec 2026 10:00:00 GMT" => 60 }.each do |header, expected|
      stub_groq.to_return(status: 429, headers: { "retry-after" => header }.compact)
      error = assert_raises(GroqTranscriptionClient::RateLimited, header.inspect) { transcribe }
      assert_equal expected, error.retry_after, header.inspect
    end
  end

  test "5xx と 422・498 は Retryable にする" do
    [ 500, 502, 503, 422, 498 ].each do |status|
      stub_groq.to_return(status:)
      assert_raises(GroqTranscriptionClient::Retryable, status.to_s) { transcribe }
    end
  end

  test "時間切れと切断は Retryable にする" do
    [ Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNRESET, SocketError ].each do |exception|
      stub_groq.to_raise(exception)
      assert_raises(GroqTranscriptionClient::Retryable, exception.name) { transcribe }
    end
  end

  test "そのほかの 4xx は Fatal にする" do
    [ 400, 401, 403, 404, 413 ].each do |status|
      stub_groq.to_return(status:)
      assert_raises(GroqTranscriptionClient::Fatal, status.to_s) { transcribe }
    end
  end

  test "返事が JSON でない・全文がないときは Retryable にし、例外に本文を入れない" do
    [ "himitsu", '[ "himitsu" ]', '{"himitsu":1}' ].each do |body|
      stub_groq.to_return(status: 200, body:)
      error = assert_raises(GroqTranscriptionClient::Retryable, body) { transcribe }
      assert_not_includes error.message, "himitsu"
      assert_nil error.cause
    end
  end

  test "ログと例外には、状態コードと秒数だけを残す" do
    stub_groq.to_return(status: 400, body: { error: { message: "himitsu" } }.to_json)
    error = assert_raises(GroqTranscriptionClient::Fatal) { transcribe }
    assert_includes error.message, "400"
    assert_not_includes error.message, "himitsu"

    stub_success(text: "himitsu", segments: [ { start: 0, end: 1, text: "himitsu" } ])
    transcribe
    assert_match(/状態コード 400・\d+\.\d秒/, @log.string)
    assert_match(/状態コード 200・\d+\.\d秒/, @log.string)
    assert_not_includes @log.string, "himitsu"
  end

  # --- 設定 ---

  test "API キーがなければ、送らずに例外にする" do
    with_env("GROQ_API_KEY", nil) do
      assert_raises(KeyError) { GroqTranscriptionClient.transcribe(@audio.path, model: MODEL) }
    end
    assert_not_requested :post, GroqTranscriptionClient::URL
  end

  test "つなぐまで10秒、返事は120秒まで待つ" do
    stub_success
    options = nil
    original = Faraday.method(:new)
    Faraday.define_singleton_method(:new) { |**args, &block| original.call(**args, &block).tap { |connection| options = connection.options } }
    transcribe
    assert_equal [ 10, 120 ], [ options&.open_timeout, options&.timeout ]
  ensure
    Faraday.define_singleton_method(:new, original) if original
  end

  test "使うモデルは環境変数で変えられ、空なら決めた2つを使う" do
    default = %w[whisper-large-v3 whisper-large-v3-turbo]
    { nil => default, "" => default, "whisper-large-v3" => %w[whisper-large-v3], "a, b" => %w[a b] }.each do |value, expected|
      with_env("GROQ_MODELS", value) { assert_equal expected, GroqTranscriptionClient.models, value.inspect }
    end
  end
end
