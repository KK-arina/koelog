require "test_helper"

class ApplicationJobTest < ActiveJob::TestCase
  # ジョブの引数は ID だけにして、perform の中で find する（docs/issues.md の共通ルール）
  class FindUserJob < ApplicationJob
    def perform(user_id)
      User.find(user_id)
    end
  end

  class BrokenJob < ApplicationJob
    def perform
      raise "想定外のエラー"
    end
  end

  test "レコードがもう削除されているジョブは、例外にせず静かに終わる" do
    assert_nothing_raised { FindUserJob.perform_now(0) }
  end

  test "ほかの例外は捨てずに、そのまま出す" do
    assert_raises(RuntimeError) { BrokenJob.perform_now }
  end
end
