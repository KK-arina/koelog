require "test_helper"

class RecordingsHelperTest < ActionView::TestCase
  test "recording_duration は、時間・分・秒の形にする（端数は切り捨て）" do
    { 5520 => "1時間32分", 3900 => "1時間05分", 3600 => "1時間00分", 3599.99 => "59分", 2520 => "42分", 60 => "1分", 59.99 => "59秒", 30 => "30秒" }.each do |seconds, text|
      assert_equal text, recording_duration(BigDecimal(seconds.to_s))
    end
  end

  test "recording_duration は、長さがまだ分からなければ nil" do
    assert_nil recording_duration(nil)
  end

  test "状態バッジは、どの状態でも日本語で表示する" do
    { uploaded: "待機中", splitting: "変換中", transcribing: "文字起こし中", completed: "完了", failed: "失敗" }.each do |status, text|
      badge = Nokogiri::HTML5.fragment(recording_status_badge(Recording.new(status: status)))
      assert_equal text, badge.text
    end
    # 状態を足したときに、色の書き忘れで画面が落ちないように
    assert_equal Recording.statuses.keys.sort, RecordingsHelper::RECORDING_STATUS_COLORS.keys.sort
  end

  test "文字起こし中のバッジは、チャンクを作ったあとなら終わった数も表示する" do
    badge = Nokogiri::HTML5.fragment(recording_status_badge(recordings(:processing)))
    assert_equal "文字起こし中 4/10", badge.text
  end
end
