require "test_helper"

class AudioProbeTest < ActiveSupport::TestCase
  setup do
    @dir = Pathname(Dir.mktmpdir)
    # ログを文字として受け取り、中身を調べる
    @log = StringIO.new
    @original_logger = Rails.logger
    Rails.logger = ActiveSupport::Logger.new(@log)
  end

  teardown do
    Rails.logger = @original_logger
    FileUtils.rm_rf(@dir)
  end

  def write_audio(name, bytes)
    @dir.join(name).tap { |path| path.binwrite(bytes) }
  end

  test "MP3 と WAV の長さを、秒（小数第2位まで）で返す" do
    # MP3 は、ffprobe の版によって 1.04 か 1.0 になる（開発は 1.04、CI は 1.0）
    assert_in_delta 1.0, AudioProbe.duration(file_fixture("short.mp3")), 0.05
    assert_equal 1.0, AudioProbe.duration(file_fixture("short.wav"))
  end

  # ffprobe は、壊れていても終了コード 0 で「N/A」や 0 に近い長さを返すことがある
  test "長さが分からないファイルは nil" do
    wav = file_fixture("short.wav").binread
    data_at = wav.index("data") + 8
    no_audio = wav[0, data_at - 4] + [ 0 ].pack("V")
    {
      "zero.mp3" => BROKEN_MP3,
      "no_audio.wav" => no_audio,
      # 2バイト（16kHz なら 0.0001秒）。小数第2位まででは 0 になる
      "too_short.wav" => wav[0, data_at - 4] + [ 2 ].pack("V") + "\0\0",
      "empty.mp3" => ""
    }.each do |name, bytes|
      assert_nil AudioProbe.duration(write_audio(name, bytes)), name
    end
  end

  test "拡張子と中身の形式が違うファイルは読まない" do
    assert_nil AudioProbe.duration(write_audio("mp3_inside.wav", file_fixture("short.mp3").binread))
  end

  test "時間がかかりすぎたら打ち切って nil。ログには終了コードだけを残す" do
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    with_ffprobe("exec /bin/sleep 5") do
      assert_nil AudioProbe.duration(@dir.join("himitsu.mp3"), timeout: 1)
    end

    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at, :<, 4
    assert_includes @log.string, "終了コード 124"
    assert_not_includes @log.string, "himitsu"
  end

  test "ffprobe が入っていなければ、ファイルのせいにせず例外にする" do
    with_ffprobe(nil) do
      error = assert_raises(RuntimeError) { AudioProbe.duration(file_fixture("short.mp3")) }
      assert_match "ffprobe を実行できません", error.message
    end
  end
end
