require "test_helper"

class AudioSplitterTest < ActiveSupport::TestCase
  setup do
    @recording = recordings(:meeting)
    # ログを文字として受け取り、中身を調べる
    @log = StringIO.new
    @original_logger = Rails.logger
    Rails.logger = ActiveSupport::Logger.new(@log)
  end

  teardown do
    Rails.logger = @original_logger
    FileUtils.rm_rf(Rails.configuration.x.tmp_audio_root)
  end

  # 一時音声の場所に、テスト用の音声を ffmpeg で作る。大きい音声をリポジトリに入れないため
  def make_audio(name, *options, source: "sine=d=3")
    FileUtils.mkdir_p(@recording.tmp_audio_dir)
    path = @recording.tmp_audio_dir.join(name)
    assert system("ffmpeg", "-nostdin", "-v", "error", "-f", "lavfi", "-i", source, *options, path.to_s), "#{name} を作れません"
    path
  end

  def build_chunk(start_seconds: 1, duration_seconds: 1)
    @recording.transcription_chunks.build(position: 0, start_seconds:, duration_seconds:)
  end

  # 長さを変えて、チャンクの [ 開始位置, 長さ ] を調べる
  def ranges_for(duration, mode: :standard)
    @recording.transcription_chunks.delete_all
    @recording.update!(duration_seconds: duration, transcription_mode: mode)
    AudioSplitter.create_chunks!(@recording).map { |chunk| [ chunk.start_seconds.to_f, chunk.duration_seconds.to_f ] }
  end

  # [ サンプリング周波数, チャンネル数, ビットレート ]
  def audio_info(path)
    output, = Open3.capture2("ffprobe", "-v", "error", "-show_entries", "stream=sample_rate,channels,bit_rate", "-of", "csv=p=0", path.to_s)
    output.strip.split(",").map(&:to_i)
  end

  # 音声と画像の数
  def stream_count(path)
    output, = Open3.capture2("ffprobe", "-v", "error", "-show_entries", "stream=index", "-of", "csv=p=0", path.to_s)
    output.lines.size
  end

  def files
    @recording.tmp_audio_dir.children.map { |path| path.basename.to_s }
  end

  # --- create_chunks! ---

  test "25分の録音は、10分・10分・5分の3つに分かれる" do
    @recording.update!(duration_seconds: 1500.03, chunks_count: 0)
    chunks = AudioSplitter.create_chunks!(@recording)

    assert_equal [ 0, 1, 2 ], chunks.map(&:position)
    assert_equal [ 0, 600, 1200 ], chunks.map(&:start_seconds)
    assert_equal [ 600, 600, BigDecimal("300.03") ], chunks.map(&:duration_seconds)
    assert chunks.all?(&:pending?)
    assert_equal 3, @recording.reload.chunks_count
  end

  test "話者識別モードは、30分ごとに分かれる" do
    assert_equal [ [ 0, 1800 ], [ 1800, 1800 ], [ 3600, 400 ] ], ranges_for(4000, mode: :speaker)
  end

  test "最後の残りが1秒未満なら、前のチャンクに足す" do
    {
      0.5 => [ [ 0, 0.5 ] ],
      600 => [ [ 0, 600 ] ],
      600.99 => [ [ 0, 600.99 ] ],
      601 => [ [ 0, 600 ], [ 600, 1 ] ],
      1200.03 => [ [ 0, 600 ], [ 600, 600.03 ] ]
    }.each do |duration, expected|
      assert_equal expected, ranges_for(duration), "#{duration}秒"
    end
  end

  test "2回呼んでも増えず、前に作ったチャンクを返す" do
    first = AudioSplitter.create_chunks!(@recording)
    assert_equal 10, first.size
    assert_no_difference("TranscriptionChunk.count") do
      assert_equal first, AudioSplitter.create_chunks!(@recording)
    end
  end

  # 同時に2回呼ばれても二重に作らないよう、録音の行をロックしてから、チャンクがあるかを見る
  test "録音の行をロックしてから作る" do
    assert_queries_match(/"recordings".*FOR UPDATE/, count: 1) { AudioSplitter.create_chunks!(@recording) }
  end

  test "長さが分からない録音は、チャンクを作らず例外にする" do
    @recording.update!(duration_seconds: nil)
    assert_no_difference("TranscriptionChunk.count") do
      assert_raises(ArgumentError) { AudioSplitter.create_chunks!(@recording) }
    end
  end

  # --- extract ---

  test "25分の MP3 128kbps を切り出すと、どれも 25MB 未満で、終わったら残らない" do
    # 1秒の音声をつなげて、25分（128kbps は1秒16,000バイト）にする。25分ぶんを変換すると時間がかかるため
    second = make_audio("second.mp3", "-ac", "2", "-b:a", "128k", "-write_xing", "0", "-id3v2_version", "0", source: "sine=d=1:r=44100")
    source = @recording.tmp_audio_dir.join("original.mp3")
    source.binwrite((second.binread * 1500).byteslice(0, 1500 * 16_000))
    second.delete
    @recording.update!(duration_seconds: AudioProbe.duration(source))

    results = AudioSplitter.create_chunks!(@recording).map do |chunk|
      AudioSplitter.extract(chunk) { |path| [ AudioProbe.duration(path), path.size ] }
    end

    assert_equal 3, results.size
    results.zip([ 600, 600, 300 ]) do |(seconds, bytes), expected|
      assert_in_delta expected, seconds, 0.2
      assert_operator bytes, :<, 25.megabytes
    end
    assert_equal [ "original.mp3" ], files
  end

  # VP-20 の録音形式。MP3 はそのまま切り出し、WAV は変換する
  test "VP-20 の4つの形式を切り出せる" do
    {
      "MP3 128kbps" => [ "original.mp3", %w[-ar 44100 -ac 2 -b:a 128k], [ 44_100, 2, 128_000 ] ],
      "MP3 32kbps" => [ "original.mp3", %w[-ar 44100 -ac 1 -b:a 32k], [ 44_100, 1, 32_000 ] ],
      "MP3 8kbps" => [ "original.mp3", %w[-ar 8000 -ac 1 -b:a 8k], [ 8_000, 1, 8_000 ] ],
      "WAV" => [ "original.wav", %w[-ar 22050 -ac 2], [ 16_000, 1, 32_000 ] ]
    }.each do |label, (name, options, expected)|
      source = make_audio(name, *options)
      AudioSplitter.extract(build_chunk) do |path|
        assert_in_delta 1.0, AudioProbe.duration(path), 0.2, label
        assert_equal expected, audio_info(path), label
      end
      source.delete
    end
  end

  test "話者識別モードは、MP3 も 16kHz・モノラル・32kbps に変換する" do
    @recording.speaker!
    make_audio("original.mp3", "-ar", "44100", "-ac", "2", "-b:a", "128k")
    AudioSplitter.extract(build_chunk) { |path| assert_equal [ 16_000, 1, 32_000 ], audio_info(path) }
  end

  test "開始位置から切り出す" do
    # はじめの2秒は無音で、そのあと音が鳴る
    make_audio("original.mp3", "-af", "adelay=2000")
    silent = AudioSplitter.extract(build_chunk(start_seconds: 0)) { |path| peak(path) }
    loud = AudioSplitter.extract(build_chunk(start_seconds: 3)) { |path| peak(path) }
    assert_operator silent, :<, 100
    assert_operator loud, :>, 1_000
  end

  test "録音に付いた曲名などの情報は、切り出したファイルに入れない" do
    source = make_audio("original.mp3", "-metadata", "title=himitsu", "-id3v2_version", "4")
    assert_includes source.binread, "himitsu"
    AudioSplitter.extract(build_chunk) { |path| assert_not_includes path.binread, "himitsu" }
  end

  test "録音に付いた画像は、切り出したファイルに入れない" do
    make_audio("original.mp3", "-f", "lavfi", "-i", "color=s=32x32:r=1:d=1", "-map", "0", "-map", "1", "-c:v", "png")
    assert_equal 2, stream_count(@recording.tmp_audio_path)
    AudioSplitter.extract(build_chunk) { |path| assert_equal 1, stream_count(path) }
  end

  test "名前と中身の形式が違う音声は、切り出さない" do
    make_audio("original.wav", "-f", "mp3")
    assert_raises(AudioSplitter::ExtractFailed) { AudioSplitter.extract(build_chunk) { flunk } }
  end

  test "ブロックの中で例外が起きても、切り出したファイルだけを消す" do
    make_audio("original.mp3")
    error = assert_raises(RuntimeError) do
      AudioSplitter.extract(build_chunk) do |path|
        assert path.exist?
        raise "API のエラー"
      end
    end
    assert_equal "API のエラー", error.message
    assert_equal [ "original.mp3" ], files
  end

  test "前に消し忘れたファイルがあっても、上書きして切り出す" do
    make_audio("original.mp3")
    @recording.tmp_audio_dir.join("chunk_0.mp3").write("old")
    AudioSplitter.extract(build_chunk) { |path| assert_in_delta 1.0, AudioProbe.duration(path), 0.2 }
  end

  # 終わりより後ろを切り出すと、ffmpeg は終了コード 0 で、読めないファイルを作る
  test "録音の終わりより後ろは ExtractFailed にし、ブロックを呼ばない" do
    make_audio("original.mp3")
    assert_raises(AudioSplitter::ExtractFailed) do
      AudioSplitter.extract(build_chunk(start_seconds: 60)) { flunk "ブロックが呼ばれました" }
    end
    assert_equal [ "original.mp3" ], files
  end

  test "元の音声が消えていたら SourceMissing にする" do
    assert_raises(AudioSplitter::SourceMissing) do
      AudioSplitter.extract(build_chunk) { flunk "ブロックが呼ばれました" }
    end
  end

  test "時間がかかりすぎたら打ち切って ExtractFailed。ログには番号と終了コードだけを残す" do
    make_audio("original.mp3")
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    with_ffmpeg("echo himitsu >&2; exec /bin/sleep 5") do
      assert_raises(AudioSplitter::ExtractFailed) { AudioSplitter.extract(build_chunk, timeout: 1) { flunk } }
    end

    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at, :<, 4
    assert_includes @log.string, "終了コード 124"
    assert_not_includes @log.string, "himitsu"
    assert_not_includes @log.string, "original"
  end

  test "ffmpeg が入っていなければ、音声のせいにせず別の例外にする" do
    make_audio("original.mp3")
    with_ffmpeg(nil) do
      error = assert_raises(RuntimeError) { AudioSplitter.extract(build_chunk) { flunk } }
      assert_match "ffmpeg を実行できません", error.message
    end
  end
end
