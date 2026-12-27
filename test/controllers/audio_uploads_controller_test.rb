require "test_helper"

class AudioUploadsControllerTest < ActionDispatch::IntegrationTest
  teardown { FileUtils.rm_rf(Rails.configuration.x.tmp_upload_root) }

  def start_upload(filename: "251208_0012.MP3", byte_size: file_fixture("short.mp3").size)
    post audio_uploads_path, params: { audio_upload: { filename:, byte_size: } }, as: :json
    response.parsed_body["token"]
  end

  def put_chunk(token, data, offset: 0)
    # Rack のテスト用の処理が文字列を書き換えるので、コピーを渡す（渡さないと Ruby 3.4 の警告が出る）
    put audio_upload_path(token, offset:), params: data.dup, headers: { "Content-Type" => "application/octet-stream" }
  end

  test "始めるとトークンを返し、送った分の大きさを返す" do
    data = file_fixture("short.mp3").binread
    log_in_as(users(:mahi))
    token = start_upload
    assert_response :created

    put_chunk(token, data[0, 5_000])
    assert_response :ok
    assert_equal({ "received" => 5_000 }, response.parsed_body)

    put_chunk(token, data[5_000..], offset: 5_000)
    assert_equal({ "received" => data.bytesize }, response.parsed_body)
  end

  test "形式とサイズは、送る前に日本語のエラーで断る" do
    log_in_as(users(:mahi))

    start_upload(filename: "meeting.m4a")
    assert_response :unprocessable_content
    assert_equal "MP3 か WAV のファイルを選んでください", response.parsed_body["error"]

    start_upload(byte_size: 600.megabytes + 1)
    assert_response :unprocessable_content
    assert_equal "600MB までのファイルを選んでください", response.parsed_body["error"]
  end

  test "中身が MP3・WAV でなければ、最初の分で断る" do
    log_in_as(users(:mahi))
    put_chunk(start_upload(byte_size: 10), "0123456789")

    assert_response :unprocessable_content
    assert_equal "MP3 か WAV のファイルを選んでください", response.parsed_body["error"]
  end

  test "位置がずれていたら 409 と、受け取り済みの大きさを返す" do
    data = file_fixture("short.mp3").binread
    log_in_as(users(:mahi))
    token = start_upload
    put_chunk(token, data[0, 5_000])
    put_chunk(token, data[0, 5_000])

    assert_response :conflict
    assert_equal({ "received" => 5_000 }, response.parsed_body)
  end

  test "ほかの人のアップロードと、ないアップロードは 404" do
    log_in_as(users(:mahi))
    other = AudioUpload.start(user: users(:google_only), filename: "a.mp3", byte_size: 10)

    put_chunk(other.token, "0123456789")
    assert_response :not_found
    put_chunk("0" * 32, "0123456789")
    assert_response :not_found
  end

  test "未ログインなら、ログイン画面へ移さず 401 を返す" do
    start_upload
    assert_response :unauthorized
    put_chunk("0" * 32, "0123456789")
    assert_response :unauthorized
  end

  test "タイトルとファイル名を、ログに出さない" do
    filter = ActiveSupport::ParameterFilter.new(Rails.configuration.filter_parameters)
    params = { "recording" => { "title" => "定例会議", "recorded_on" => "2026-12-08" }, "audio_upload" => { "filename" => "定例会議.mp3" } }

    assert_equal({ "recording" => { "title" => "[FILTERED]", "recorded_on" => "2026-12-08" }, "audio_upload" => { "filename" => "[FILTERED]" } }, filter.filter(params))
  end

  # config/puma.rb の上限より1回分が大きいと、すべての送信が 413 になる
  test "1回に送る大きさは、Puma の上限より小さい" do
    limit = Rails.root.join("config/puma.rb").read[/^http_content_length_limit (\d+) \* 1024 \* 1024$/, 1].to_i.megabytes

    assert_operator AudioUpload::CHUNK_BYTES, :<, limit
  end
end
