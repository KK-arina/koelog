# ログイン・ログアウト（#7）。画面は docs/screen_flow.md の 01。
# Google・LINE のボタンは #32・#33 で足す
class SessionsController < ApplicationController
  skip_before_action :require_login
  before_action :redirect_if_logged_in, only: %i[new create]

  def new
    @login_form = LoginForm.new
    @return_to = safe_return_to
  end

  def create
    @login_form = LoginForm.new(login_params)
    # 戻り先は reset_session（log_in の中）の前に取っておく。セッションではなくフォームで運ぶので消えない
    @return_to = safe_return_to
    user = @login_form.authenticate

    if user
      log_in(user)
      redirect_to @return_to || recordings_path, notice: "ログインしました"
    else
      # メールとパスワードのどちらが違うかは言わない（パスワードの欄は Rails が値を入れないので空になる）
      @login_form.errors.add(:base, :login_failed)
      render :new, status: :unprocessable_content
    end
  end

  # ログインしていなくても受け付ける（セッションが切れたあとに押しても、ログイン画面に着くだけ）。
  # DELETE のあとは 303 にする（302 だと Turbo の fetch が DELETE のまま次のページを取りに行くことがあるため）
  def destroy
    log_out
    redirect_to login_path, notice: "ログアウトしました", status: :see_other
  end

  private

  # Rails 8 の params.expect：形が違う送信（session がない・配列など）は 400 にする
  def login_params
    params.expect(session: %i[email password])
  end

  # redirect_to パラメータが安全なパスのときだけ使う。それ以外は nil（ログイン後は録音一覧へ）
  def safe_return_to
    path = params[:redirect_to]
    path if safe_redirect_path?(path)
  end
end
