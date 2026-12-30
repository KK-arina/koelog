require "test_helper"

class AudioUploadTest < ActiveSupport::TestCase
  teardown do
    FileUtils.rm_rf(Rails.configuration.x.tmp_upload_root)
    FileUtils.rm_rf(Rails.configuration.x.tmp_audio_root)
  end

  def start(filename: "251208_0012.MP3", byte_size: 1_000, user: users(:mahi))
    AudioUpload.start(user:, filename:, byte_size:)
  end

  # test/fixtures/files の音声を、1回で送り終えた状態にする
  def send_file(name, filename: name)
    path = file_fixture(name)
    start(filename:, byte_size: path.size).tap do |upload|
      path.open("rb") { |io| upload.append(io, offset: 0, length: path.size) }
    end
  end

  # 録音のフォルダへ移す。/tmp は開発のコンテナでは別のディスクで、移動できないので使わない
  def move(upload)
    dir = Rails.configuration.x.tmp_audio_root.join("1")
    FileUtils.rm_rf(dir)
    FileUtils.mkdir_p(dir)
    upload.move_to(dir)
    dir
  end

  def assert_rejected(code, &block)
    assert_equal code, assert_raises(AudioUpload::Rejected, &block).code
  end

  # --- 始める ---

  test "拡張子は .mp3 と .wav だけ（大文字でもよい）" do
    %w[a.mp3 a.MP3 a.wav a.WAV].each { |filename| assert_equal filename, start(filename:).filename }
    [ "a.m4a", "a", "mp3", "", nil ].each { |filename| assert_rejected(:invalid_type) { start(filename:) } }
  end

  test "サイズは1バイトから 600MB まで" do
    assert start(byte_size: 1)
    assert start(byte_size: 600.megabytes)
    assert_rejected(:too_large) { start(byte_size: 600.megabytes + 1) }
    assert_rejected(:empty) { start(byte_size: 0) }
    assert_rejected(:empty) { start(byte_size: nil) }
  end

  test "ファイル名は255文字まで" do
    assert start(filename: "あ" * 251 + ".mp3")
    assert_rejected(:name_too_long) { start(filename: "あ" * 252 + ".mp3") }
  end

  test "1時間より前に止まったファイルは、次に始めるときに消す。ほかの人のものは消さない" do
    old = start
    recent = start
    other = start(user: users(:google_only))
    [ old, other ].each do |upload|
      Rails.configuration.x.tmp_upload_root.glob("*/#{upload.token}/audio").each { |path| path.utime(2.hours.ago.to_time, 2.hours.ago.to_time) }
    end
    start

    assert_nil AudioUpload.find(user: users(:mahi), token: old.token)
    assert AudioUpload.find(user: users(:mahi), token: recent.token)
    assert AudioUpload.find(user: users(:google_only), token: other.token)
  end

  # --- 探す ---

  test "自分のものだけを、ファイル名とサイズつきで探せる" do
    upload = start
    found = AudioUpload.find(user: users(:mahi), token: upload.token)

    assert_equal [ "251208_0012.MP3", 1_000 ], [ found.filename, found.byte_size ]
    assert_nil AudioUpload.find(user: users(:google_only), token: upload.token)
  end

  test "形の違うトークンでは探さない（../ で、ほかの人のフォルダを指せない）" do
    other = start(user: users(:google_only))

    [ "../#{users(:google_only).id}/#{other.token}", nil, "", "0" * 32, [ "0" * 32 ] ].each do |token|
      assert_nil AudioUpload.find(user: users(:mahi), token:)
    end
  end

  # --- 足す ---

  test "分けて送った音声が、元と同じ中身になる" do
    data = file_fixture("short.mp3").binread
    upload = start(byte_size: data.bytesize)
    upload.append(StringIO.new(data[0, 5_000]), offset: 0, length: 5_000)
    assert_equal 5_000, upload.received_bytes
    assert_not upload.complete?

    rest = data[5_000..]
    upload.append(StringIO.new(rest), offset: 5_000, length: rest.bytesize)
    assert upload.complete?

    assert_equal data, move(upload).join("original.mp3").binread
  end

  test "同じ分が2回届いても、二重に足さない" do
    data = file_fixture("short.mp3").binread
    upload = start(byte_size: data.bytesize)
    upload.append(StringIO.new(data[0, 5_000]), offset: 0, length: 5_000)

    assert_raises(AudioUpload::OffsetMismatch) { upload.append(StringIO.new(data[0, 5_000]), offset: 0, length: 5_000) }
    assert_equal 5_000, upload.received_bytes
  end

  test "ほかの処理が書いている間は、終わるまで待ってから足す" do
    data = file_fixture("short.mp3").binread
    upload = start(byte_size: data.bytesize)
    path = Rails.configuration.x.tmp_upload_root.glob("*/#{upload.token}/audio").first

    thread = nil
    path.open("ab") do |file|
      file.flock(File::LOCK_EX)
      thread = Thread.new { upload.append(StringIO.new(data), offset: 0, length: data.bytesize) }
      assert_nil thread.join(0.3)
      assert_equal 0, upload.received_bytes
    end
    assert thread.join(5)
    assert upload.complete?
  end

  test "最初に伝えたサイズより多くは受け取らない" do
    upload = start(byte_size: 10)

    assert_rejected(:too_large) { upload.append(StringIO.new("x" * 11), offset: 0, length: 11) }
    assert_equal 0, upload.received_bytes
  end

  test "拡張子が .mp3 でも、中身が違えば断り、ファイルも消す" do
    upload = start(byte_size: 10)

    assert_rejected(:invalid_type) { upload.append(StringIO.new("0123456789"), offset: 0, length: 10) }
    assert_nil AudioUpload.find(user: users(:mahi), token: upload.token)
  end

  # --- 形式と移動 ---

  test "形式は拡張子ではなく中身で決め、保存する名前もそれに合わせる" do
    { "short.mp3" => [ "audio/mpeg", "original.mp3" ], "short.wav" => [ "audio/wav", "original.wav" ] }.each do |name, (content_type, saved_name)|
      upload = send_file(name, filename: "違う名前.mp3")
      assert_equal content_type, upload.content_type
      assert_equal [ saved_name ], Dir.children(move(upload))
      assert_nil AudioUpload.find(user: users(:mahi), token: upload.token)
    end
  end
end
