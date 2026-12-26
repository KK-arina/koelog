# アカウント作成（#6）。登録できるのは ALLOWED_EMAILS に入っているメールだけ。
# 許可リストの確認は User の検証（email_must_be_allowed）で行うので、ここでは調べない。
class UsersController < ApplicationController
  # ログイン前に使う画面。ログイン済みなら録音一覧へ移す（#7・#13）
  skip_before_action :require_login, only: %i[new create]
  before_action :redirect_if_logged_in, only: %i[new create]

  def new
    @user = User.new
  end

  def create
    @user = User.new(user_params)

    # context: :signup にすると、パスワードが必須になる（Google で作るとき〔#32〕は context なし）
    if @user.save(context: :signup)
      # log_in の中で reset_session してからログイン状態にする（セッション固定攻撃の対策。Authentication#log_in）
      log_in(@user)
      redirect_to recordings_path, notice: "アカウントを作成しました"
    else
      render :new, status: :unprocessable_content
    end
  end

  private

  # Rails 8 の params.expect：形が違う送信（user がない・配列など）は 400 にする
  def user_params
    params.expect(user: %i[name email password password_confirmation])
  end
end
