require "test_helper"

# 中身は #20 で作る。今は、録音が先に削除されても落ちないことだけを確かめる
class TranscribeChunkJobTest < ActiveJob::TestCase
  test "削除されたチャンクなら、静かに終わる" do
    assert_nothing_raised { TranscribeChunkJob.perform_now(0) }
  end
end
