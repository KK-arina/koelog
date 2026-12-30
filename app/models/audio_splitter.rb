require "open3"

# 録音を、文字起こしの API に送る長さに分ける（#16）。
# create_chunks! は位置と長さを DB に作るだけ。音声は、送る直前に extract で1つずつ切り出す
# （サーバーに置くのを「元の音声＋1つ分」だけにするため）
class AudioSplitter
  # 1つ分の長さ（秒）。upload_controller.js の CHUNK_SECONDS とそろえる
  CHUNK_SECONDS = { "standard" => 600, "speaker" => 1_800 }.freeze
  # 最後の残りがこれより短ければ、前のチャンクに足す（25分の録音でも、ffprobe では 1500.03秒と出るため）
  MIN_LAST_SECONDS = 1
  # これを超えたら打ち切る（秒）。本番は CPU が 0.1 しかないので、長めにする
  TIMEOUT_SECONDS = 300
  # 音声認識に合わせた形（16kHz・モノラル・32kbps の MP3）
  CONVERT_OPTIONS = %w[-ar 16000 -ac 1 -b:a 32k].freeze

  # 元の音声が消えている（Render の再起動など）。録音は interrupted にする（#20・#30）
  class SourceMissing < StandardError; end
  # 切り出せなかった。録音は ffmpeg_failed にする（#20）
  class ExtractFailed < StandardError; end

  class << self
    # チャンクを作り、position の順に返す。もう作ってあれば、何も作らずにそれを返す（ジョブがやり直されたとき）
    def create_chunks!(recording)
      recording.with_lock do
        unless recording.transcription_chunks.exists?
          raise ArgumentError, "録音 #{recording.id} の長さが分かりません" if recording.duration_seconds.nil?

          chunks = recording.transcription_chunks.create!(ranges(recording))
          recording.update!(chunks_count: chunks.size)
        end
        recording.transcription_chunks.reload.to_a
      end
    end

    # チャンクの音声を MP3 に切り出し、そのパスをブロックに渡す。ブロックが終わったら、例外のときも必ず消す。
    # 時間がかかるので、トランザクションの中では呼ばない
    def extract(chunk, timeout: TIMEOUT_SECONDS)
      recording = chunk.recording
      source = recording.tmp_audio_path
      raise SourceMissing, "録音 #{recording.id} の一時音声がありません" if source.nil?

      # original で始めない（tmp_audio_path が original.* を探すため）
      path = recording.tmp_audio_dir.join("chunk_#{chunk.position}.mp3")
      run_ffmpeg(chunk, source, path, timeout)
      yield path
    ensure
      FileUtils.rm_f(path) if path
    end

    private

    def ranges(recording)
      size = CHUNK_SECONDS.fetch(recording.transcription_mode)
      total = recording.duration_seconds
      count, rest = total.divmod(size)
      count += 1 if count.zero? || rest >= MIN_LAST_SECONDS

      Array.new(count) do |i|
        start = i * size
        { position: i, start_seconds: start, duration_seconds: i == count - 1 ? total - start : size }
      end
    end

    # 録音の終わりより後ろを切り出しても、ffmpeg は終了コード 0 で読めないファイルを作るので、長さが取れるかも見る
    def run_ffmpeg(chunk, source, path, timeout)
      _output, _error, status = Open3.capture3(*command(chunk, source, path, timeout))
      # timeout コマンドは、ffmpeg が見つからなければ 127、実行できなければ 126 で終わる
      raise "ffmpeg を実行できません（終了コード #{status.exitstatus}）" if status.exitstatus.in?([ 126, 127 ])
      return if status.success? && AudioProbe.duration(path)

      # ffmpeg のエラー文にはファイルのパスなどが入るので、残さない
      message = "録音 #{chunk.recording_id} のチャンク #{chunk.position} を切り出せませんでした（終了コード #{status.exitstatus}）"
      Rails.logger.warn(message)
      raise ExtractFailed, message
    end

    # 配列で渡し、シェルを通さない。-f で形式を決め、中身が別の形式のファイルを読ませない。
    # -map_metadata -1：録音に付いた曲名などの情報を、外の API に送らない
    def command(chunk, source, path, timeout)
      format = source.extname.delete_prefix(".")
      copy = chunk.recording.standard? && format == "mp3"
      [ "timeout", timeout.to_s, "ffmpeg", "-nostdin", "-v", "error", "-y",
        "-f", format, "-ss", chunk.start_seconds.to_s, "-i", source.to_s, "-t", chunk.duration_seconds.to_s,
        "-map", "0:a:0", "-map_metadata", "-1", *(copy ? %w[-c copy] : CONVERT_OPTIONS), "-f", "mp3", path.to_s ]
    end
  end
end
