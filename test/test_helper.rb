# カバレッジを測る（#9）。アプリのコードより先に始めないと数えられないので、いちばん先頭に置く。
# レポートは coverage/index.html。branch coverage も測る（1行に条件が並ぶ処理の、通っていない道を見るため）
require "simplecov"
SimpleCov.start "rails" do
  enable_coverage :branch
end

ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "webmock/minitest"

# 本物の API を呼ぶと例外にする（#18）。無料枠を減らさず、API キーのない CI でも通るようにするため
WebMock.disable_net_connect!(allow_localhost: true)

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # 並列のプロセスどうしで録音の id が重なるので、一時フォルダもプロセスごとに分ける（#11）
    parallelize_setup do |worker|
      Rails.configuration.x.tmp_audio_root = Rails.root.join("tmp/recordings_test", worker.to_s)
      Rails.configuration.x.tmp_upload_root = Rails.root.join("tmp/uploads_test", worker.to_s)
    end

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # ALLOWED_EMAILS をブロックの中だけ書き換え、終わったら元に戻す（nil なら未設定にする）
    def with_allowed_emails(value)
      original = ENV["ALLOWED_EMAILS"]
      ENV["ALLOWED_EMAILS"] = value
      yield
    ensure
      ENV["ALLOWED_EMAILS"] = original
    end

    # MP3 と判定されるが、長さは分からないファイル（ID3 タグのあとが全部 0）
    BROKEN_MP3 = ("ID3\x03" + "\0" * 5_000).b.freeze

    # ffprobe・ffmpeg をブロックの中だけ偽物に差し替える（#15・#16）。script が nil なら、入っていない状態にする
    def with_ffprobe(script, &) = with_fake_command("ffprobe", script, &)
    def with_ffmpeg(script, &) = with_fake_command("ffmpeg", script, &)

    def with_fake_command(name, script)
      original = ENV.fetch("PATH")
      Dir.mktmpdir do |dir|
        File.symlink("/usr/bin/timeout", File.join(dir, "timeout"))
        File.write(File.join(dir, name), "#!/bin/sh\n#{script}\n", perm: 0o755) if script
        ENV.update("PATH" => dir)
        yield
      ensure
        ENV.update("PATH" => original)
      end
    end

    # いちばん大きい音（0〜32768）
    def peak(path)
      output, = Open3.capture2("ffmpeg", "-nostdin", "-v", "quiet", "-i", path.to_s, "-f", "s16le", "-", binmode: true)
      output.unpack("s<*").map(&:abs).max
    end

    # CSRF の確認をブロックの中だけ入れ、終わったら元に戻す。
    # テスト環境は CSRF の確認が切ってあり、画面を開いてもセッションが作られない（セッション ID が空のまま）。
    # 「ログイン・アカウント作成のあとにセッションを作り直す」テストを、本番と同じ流れで確かめるために使う
    def with_forgery_protection
      original = ActionController::Base.allow_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      yield
    ensure
      ActionController::Base.allow_forgery_protection = original
    end
  end
end

module ActionDispatch
  class IntegrationTest
    # test/fixtures/users.yml の users(:mahi) のパスワード
    FIXTURE_PASSWORD = "password123"

    # ログイン画面から送ってログインする（本番と同じ道を通す）
    def log_in_as(user, password: FIXTURE_PASSWORD)
      post login_path, params: { session: { email: user.email, password: password } }
    end
  end
end
