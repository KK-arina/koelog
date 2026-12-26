# 録音（#13〜）。画面は docs/screen_flow.md の 03〜06。
# ほかの人の録音を見せないよう、必ず current_user.recordings から取得する
class RecordingsController < ApplicationController
  def index
    @recordings = current_user.recordings.for_list.load
  end
end
