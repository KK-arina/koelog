require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
# require "active_storage/engine"
require "action_controller/railtie"
# require "action_mailer/railtie"
# require "action_mailbox/engine"
# require "action_text/engine"
require "action_view/railtie"
require "action_cable/engine"
require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

# コンテナの中のフォルダ名（/app）から App になっていたので、アプリ名に直した
module Koelog
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # 画面に出す時刻は日本時間にする（Time.current / Date.current が日本時間を返す）
    # DB には今までどおり UTC で保存される
    config.time_zone = "Tokyo"

    # 画面とエラーメッセージは日本語にする（ja の翻訳は rails-i18n gem が持っている）
    config.i18n.default_locale = :ja
    # 使う言語を ja と en に限る（それ以外を指定されたらエラーにして、気づけるようにする）
    config.i18n.available_locales = %i[ja en]

    # アップロードされた音声を、文字起こしが終わるまで置くフォルダ（#11）。テストだけ test.rb で別の場所にする
    config.x.tmp_audio_root = Rails.root.join("tmp/recordings")

    # 送っている途中の音声を置く場所（#14）。同じ tmp の下なので、録音のフォルダへは移動だけで済む
    config.x.tmp_upload_root = Rails.root.join("tmp/uploads")
  end
end
