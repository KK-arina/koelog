# GoodJob が動いているかを確かめるためのジョブ（#10）
# 本物のジョブ（TranscribeRecordingJob）が動くようになったら、#19 で消す
class PingJob < ApplicationJob
  def perform(seconds = 0)
    sleep seconds
    Rails.logger.info "PingJob: pid=#{Process.pid}"
  end
end
