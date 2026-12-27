# 音声ファイルを 8MB ずつ受け取る（#14）。画面は持たず、upload_controller.js と JSON でやり取りする。
# 送り終えたあとの録音の作成は RecordingsController#create
class AudioUploadsController < ApplicationController
  rescue_from AudioUpload::Rejected do |error|
    render json: { error: error.message }, status: :unprocessable_content
  end

  # 受け取りを始める。名前とサイズを調べ、続きを送るときに使うトークンを返す
  def create
    file = params.expect(audio_upload: %i[filename byte_size])
    upload = AudioUpload.start(user: current_user, filename: file[:filename], byte_size: file[:byte_size])

    render json: { token: upload.token }, status: :created
  end

  # 続きを受け取る。本文は音声の一部そのもの。
  # 位置が合わなければ 409 と受け取り済みの大きさを返し、ブラウザはそこから送り直す
  def update
    upload = AudioUpload.find(user: current_user, token: params[:token])
    return head :not_found if upload.nil?

    status = :ok
    begin
      upload.append(request.body, offset: params[:offset].to_i, length: request.content_length.to_i)
    rescue AudioUpload::OffsetMismatch
      status = :conflict
    end
    render json: { received: upload.received_bytes }, status:
  end

  private

  # ログイン画面へ移すと、JavaScript からは成功に見えてしまうので、401 を返す
  def require_login
    head :unauthorized unless logged_in?
  end
end
