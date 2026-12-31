source "https://rubygems.org"

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem "rails", "~> 8.1.4", ">= 8.1.4.1"
# The modern asset pipeline for Rails [https://github.com/rails/propshaft]
gem "propshaft"
# Use postgresql as the database for Active Record
gem "pg", "~> 1.1"
# Use the Puma web server [https://github.com/puma/puma]
gem "puma", ">= 5.0"
# Use JavaScript with ESM import maps [https://github.com/rails/importmap-rails]
gem "importmap-rails"
# Hotwire's SPA-like page accelerator [https://turbo.hotwired.dev]
gem "turbo-rails"
# Hotwire's modest JavaScript framework [https://stimulus.hotwired.dev]
gem "stimulus-rails"
# Use Tailwind CSS [https://github.com/rails/tailwindcss-rails]
gem "tailwindcss-rails"

# Use Active Model has_secure_password [https://guides.rubyonrails.org/active_model_basics.html#securepassword]
gem "bcrypt", "~> 3.1.7"

# 日本語の翻訳（エラーメッセージ・日付の形式など）。Rails 8.1 用は 8.1 系
gem "rails-i18n", "~> 8.1.0"

# バックグラウンドのジョブ（文字起こし）を動かす（#10）。ジョブは PostgreSQL に保存するので Redis は要らない
gem "good_job", "~> 4.24", ">= 4.24.3"

# 音声ファイルの形式を、拡張子ではなく中身から判定する（#14）。Rails の依存で入っているが、
# Active Storage を読み込んでいないので、ここに書かないとアプリから使えない
gem "marcel", "~> 1.2", ">= 1.2.1"

# 文字起こしの API（Groq）に音声を送る（#18）。faraday-multipart は、ファイルを送る形式（multipart）に使う
gem "faraday", "~> 2.17"
gem "faraday-multipart", "~> 1.2"

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[ windows jruby ]

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false


group :development, :test do
  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"

  # Audits gems for known security defects (use config/bundler-audit.yml to ignore issues)
  gem "bundler-audit", require: false

  # Static analysis for security vulnerabilities [https://brakemanscanner.org/]
  gem "brakeman", require: false

  # Omakase Ruby styling [https://github.com/rails/rubocop-rails-omakase/]
  gem "rubocop-rails-omakase", require: false

  # N+1（一覧の件数だけ増えるクエリ）を見つける（#13）。設定は config/environments の development.rb と test.rb
  gem "bullet", "~> 8.3", ">= 8.3.1"
end

group :development do
  # Use console on exceptions pages [https://github.com/rails/web-console]
  gem "web-console"
end

# システムテスト（capybara / selenium-webdriver）は使わない
# 完了の判定は「統合テスト」と「実際の画面での操作チェック」で行うため

group :test do
  # テストのカバレッジを測る（#9）。1.3.2 で、Rails 8.1.4 の並列テストで HTML を作れない不具合が直った
  gem "simplecov", "~> 1.3", ">= 1.3.2", require: false

  # テスト中に本物の API を呼ばないようにする（#18）。test/test_helper.rb で読み込む
  gem "webmock", "~> 6.0", require: false
end
