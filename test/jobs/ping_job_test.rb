require "test_helper"

class PingJobTest < ActiveJob::TestCase
  test "ジョブを入れると実行される" do
    perform_enqueued_jobs { PingJob.perform_later }

    assert_performed_jobs 1, only: PingJob
  end
end
