ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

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
  end
end
