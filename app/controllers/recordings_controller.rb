# 録音（#13〜）。画面は docs/screen_flow.md の 03〜06。
# ほかの人の録音を見せないよう、必ず current_user.recordings から取得する
class RecordingsController < ApplicationController
  def index
    @recordings = current_user.recordings.for_list.load
  end

  # 見つからない録音も、ほかの人の録音も 404（あることを知らせない）
  def show
    @recording = current_user.recordings.for_list.find(params[:id])
  end

  def new
    @recording = Recording.new
  end

  # 音声は先に AudioUploadsController で受け取ってある。ここでは録音を作り、音声を録音のフォルダへ移して長さを調べる（#15）。
  # 壊れた音声なら失敗の録音になり、詳細ページに理由が出るので、「アップロードしました」は出さない
  def create
    @recording = current_user.recordings.new(params.expect(recording: %i[title recorded_on]))
    @upload = AudioUpload.find(user: current_user, token: params[:upload_token])

    if @recording.save_with_upload(@upload)
      redirect_to @recording, notice: ("アップロードしました" unless @recording.failed?)
    else
      render :new, status: :unprocessable_content
    end
  end
end
