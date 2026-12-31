# 音声1つを Groq の Whisper に送り、文字起こしの結果を受け取る（#18）。
# DB への保存・やり直し・待つ処理は、呼び出す側で行う（#20・#22）。
# 通信に時間がかかるので、トランザクションの中では呼ばない
class GroqTranscriptionClient
  URL = "https://api.groq.com/openai/v1/audio/transcriptions"
  # 先に書いたモデルから使う。環境変数 GROQ_MODELS で変えられる（モデルが廃止されたときのため）
  DEFAULT_MODELS = "whisper-large-v3,whisper-large-v3-turbo"
  # これを超えたら打ち切る（秒）。つなぐまでと、返事を待つあいだ
  OPEN_TIMEOUT_SECONDS = 10
  TIMEOUT_SECONDS = 120
  # 429 に retry-after がないときに待つ秒数
  DEFAULT_RETRY_AFTER_SECONDS = 60
  # 4xx でも、もう一度送れば通ることがあるもの（422 は Groq の公式がそう書いている。498 は混雑）
  RETRYABLE_STATUSES = [ 422, 498 ].freeze

  # 無料枠の上限（429）。retry_after 秒たてば送れる
  class RateLimited < StandardError
    attr_reader :retry_after

    def initialize(message, retry_after:)
      super(message)
      @retry_after = retry_after
    end
  end

  # もう一度送れば通るかもしれない（5xx・422・498・時間切れ・切断）
  class Retryable < StandardError; end
  # もう一度送っても通らない（キーの誤り・大きすぎる音声など）
  class Fatal < StandardError; end

  class << self
    # 使うモデルの名前（先に使う順）
    def models
      (ENV.fetch("GROQ_MODELS", nil).presence || DEFAULT_MODELS).split(",").map(&:strip)
    end

    # path の MP3 を文字起こしし、{ text:, segments: [{ start:, end:, text: }], model: } を返す。
    # 時刻は、送った音声の中での秒数
    def transcribe(path, model:)
      started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      response = post(path, model)
      build_result(response, model)
    rescue Faraday::Error => e
      raise Retryable, "Groq と通信できませんでした（#{e.class}）"
    ensure
      # API のエラー本文には送った内容が入ることがあるので、番号と秒数だけを残す
      seconds = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at).round(1)
      Rails.logger.info("Groq #{model}：状態コード #{response&.status || "なし"}・#{seconds}秒")
    end

    private

    # 音声は全部をメモリに読まず、ファイルのまま送る。元のファイル名は送らない
    def post(path, model)
      File.open(path, "rb") do |file|
        connection.post(URL, {
          model:,
          language: "ja",
          response_format: "verbose_json",
          file: Faraday::Multipart::FilePart.new(file, "audio/mpeg", "audio.mp3")
        })
      end
    end

    # キーは送るときに読む（キーがなくても、起動と CI が通るように）
    def connection
      Faraday.new(
        headers: { "Authorization" => "Bearer #{ENV.fetch("GROQ_API_KEY")}" },
        request: { open_timeout: OPEN_TIMEOUT_SECONDS, timeout: TIMEOUT_SECONDS }
      ) { |builder| builder.request :multipart }
    end

    def build_result(response, model)
      raise_error(response) unless response.success?

      body = parse(response.body)
      # 例外には本文を入れない（文字起こしの結果が、ログや Sentry に出ないように）
      raise Retryable, "Groq の返事を読めませんでした" unless body.is_a?(Hash) && body[:text].is_a?(String)

      segments = Array(body[:segments]).map do |segment|
        { start: segment[:start], end: segment[:end], text: segment[:text].to_s.strip }
      end
      # 返事にモデル名がなければ、送った名前を使う
      { text: body[:text].strip, segments:, model: body[:model].presence || model }
    end

    # JSON::ParserError のメッセージには本文が入るので、外に出さない
    def parse(body)
      JSON.parse(body, symbolize_names: true)
    rescue JSON::ParserError
      nil
    end

    def raise_error(response)
      status = response.status
      message = "Groq が状態コード #{status} を返しました"
      raise RateLimited.new(message, retry_after: retry_after(response)) if status == 429
      raise Retryable, message if status >= 500 || status.in?(RETRYABLE_STATUSES)

      raise Fatal, message
    end

    # 小数は切り上げる。数字でなければ、決めた秒数にする
    def retry_after(response)
      seconds = Float(response.headers.fetch("retry-after", nil), exception: false)
      seconds&.positive? ? seconds.ceil : DEFAULT_RETRY_AFTER_SECONDS
    end
  end
end
