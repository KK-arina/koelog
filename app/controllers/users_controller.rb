# アカウント作成（#6）。登録できるのは ALLOWED_EMAILS に入っているメールだけ。
# 許可リストの確認は User の検証（email_must_be_allowed）で行うので、ここでは調べない。
# current_user・ログイン済みのときの振り分けは #7 で入れる。
class UsersController < ApplicationController
  def new
    @user = User.new
  end

  def create
    @user = User.new(user_params)

    # context: :signup にすると、パスワードが必須になる（Google で作るとき〔#32〕は context なし）
    if @user.save(context: :signup)
      # セッション固定攻撃を防ぐため、ログイン状態にする前にセッションを作り直す
      reset_session
      session[:user_id] = @user.id
      redirect_to root_path, notice: "アカウントを作成しました"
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
