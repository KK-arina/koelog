require "open3"

# 音声の長さを ffprobe で調べる（#15）。
# ffprobe は、壊れたファイルでも終了コード 0 で「N/A」を返すことがあるので、0 より大きい数字が取れたかで判断する
class AudioProbe
  # これを超えたら打ち切る（秒）。10時間の MP3 でも、ふつうは1秒かからない
  TIMEOUT_SECONDS = 30

  class << self
    # 秒（小数第2位まで。DB の列に合わせる）。分からなければ nil。拡張子は .mp3 か .wav
    def duration(path, timeout: TIMEOUT_SECONDS)
      output, _error, status = Open3.capture3(*command(path, timeout))
      # timeout コマンドは、ffprobe が見つからなければ 127、実行できなければ 126 で終わる
      raise "ffprobe を実行できません（終了コード #{status.exitstatus}）" if status.exitstatus.in?([ 126, 127 ])

      seconds = Float(output, exception: false)&.round(2)
      return seconds if status.success? && seconds&.positive?

      # ffprobe のエラー文にはファイルのパスなどが入るので、ログには残さない
      Rails.logger.warn("音声の長さを調べられませんでした（終了コード #{status.exitstatus}）")
      nil
    end

    private

    # 配列で渡し、シェルを通さない。打ち切りに Ruby の Timeout を使わないのは、ffprobe が終わるまで待ってしまうため。
    # -f で形式を決め、中身が別の形式のファイルを読ませない
    def command(path, timeout)
      [ "timeout", timeout.to_s, "ffprobe", "-v", "error", "-f", path.extname.delete_prefix("."),
        "-show_entries", "format=duration", "-of", "default=noprint_wrappers=1:nokey=1", path.to_s ]
    end
  end
end
