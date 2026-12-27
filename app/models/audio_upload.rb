# 送っている途中の音声ファイル（#14）。DB には入れず、フォルダに置くだけ。
# ブラウザが 8MB ずつ順番に送り、届いた分をファイルの後ろに足していく。送り終えたら録音（Recording）を作り、
# tmp/recordings/{id}/ へ移動する。Puma と Rack が同じ内容を二重に一時保存するのを避け、途中で切れても続きから送れるようにするため。
#
# 置き場所：tmp/uploads/{利用者の id}/{トークン}/ の下の audio（音声）と info.json（ファイル名とサイズ）
class AudioUpload
  MAX_BYTES = 600.megabytes
  # 1回に送る大きさ。変えるときは config/puma.rb の http_content_length_limit も見直す
  CHUNK_BYTES = 8.megabytes
  EXTENSIONS = %w[.mp3 .wav].freeze
  # Marcel の判定 => DB に保存する形式。WAV は audio/x-wav と判定されるので audio/wav にそろえる
  CONTENT_TYPES = { "audio/mpeg" => "audio/mpeg", "audio/x-wav" => "audio/wav" }.freeze
  # 途中でやめたファイルを、次のアップロードのときに消すまでの時間
  EXPIRES_IN = 1.hour
  TOKEN_FORMAT = /\A\h{32}\z/

  # 受け取れないファイル。code は config/locales/ja.yml の audio_uploads.errors の名前
  class Rejected < StandardError
    attr_reader :code

    def initialize(code)
      @code = code
      super(I18n.t(code, scope: "audio_uploads.errors"))
    end
  end

  # 送ってきた位置が、受け取り済みの大きさと合わない（送り直しのとき）
  class OffsetMismatch < StandardError; end

  attr_reader :token, :filename, :byte_size

  class << self
    # 送る前に、名前とサイズだけで断れるものを断る
    def start(user:, filename:, byte_size:)
      filename = File.basename(filename.to_s)
      byte_size = byte_size.to_i
      raise Rejected, :invalid_type unless EXTENSIONS.include?(File.extname(filename).downcase)
      raise Rejected, :name_too_long if filename.length > 255
      raise Rejected, :empty unless byte_size.positive?
      raise Rejected, :too_large if byte_size > MAX_BYTES

      delete_expired(user)
      new(user:, token: SecureRandom.hex(16), filename:, byte_size:).tap(&:create_files)
    end

    # ほかの人のもの・消えたもの・形の違うトークンは nil
    def find(user:, token:)
      return unless token.is_a?(String) && token.match?(TOKEN_FORMAT)

      info = JSON.parse(root(user).join(token, "info.json").read, symbolize_names: true)
      new(user:, token:, **info)
    rescue Errno::ENOENT
      nil
    end

    def root(user)
      Rails.configuration.x.tmp_upload_root.join(user.id.to_s)
    end

    private

    def delete_expired(user)
      root(user).glob("*/audio").each do |path|
        FileUtils.rm_rf(path.dirname) if path.mtime < EXPIRES_IN.ago
      end
    end
  end

  def initialize(user:, token:, filename:, byte_size:)
    @dir = self.class.root(user).join(token)
    @token = token
    @filename = filename
    @byte_size = byte_size
  end

  def create_files
    FileUtils.mkdir_p(@dir)
    FileUtils.touch(audio_path)
    @dir.join("info.json").write({ filename:, byte_size: }.to_json)
  end

  # 届いた分を後ろに足す。offset は、ブラウザが「ここから」と考えている位置。
  # 同じ分が2回届いても二重に足さないよう、鍵（flock）をかけて、今の大きさと比べてから書く
  def append(io, offset:, length:)
    audio_path.open("ab") do |file|
      file.flock(File::LOCK_EX)
      raise OffsetMismatch unless offset == file.size
      raise Rejected, :too_large if offset + length > byte_size

      IO.copy_stream(io, file)
    end
    # 最初の分が届いた時点で中身を調べ、違う形式なら残りを送らせない
    reject_wrong_content if offset.zero?
  end

  def received_bytes
    audio_path.size
  end

  def complete?
    received_bytes == byte_size
  end

  # ファイルの中身から判定した形式。MP3・WAV でなければ nil
  def content_type
    CONTENT_TYPES[Marcel::MimeType.for(audio_path)]
  end

  # 録音のフォルダへ移す。利用者の付けた名前はパスに使わない
  def move_to(dir)
    FileUtils.mkdir_p(dir)
    File.rename(audio_path, dir.join("original#{content_type == "audio/wav" ? ".wav" : ".mp3"}"))
    delete
  end

  private

  def audio_path
    @dir.join("audio")
  end

  def reject_wrong_content
    return if content_type

    delete
    raise Rejected, :invalid_type
  end

  def delete
    FileUtils.rm_rf(@dir)
  end
end
