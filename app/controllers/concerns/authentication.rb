# ログイン状態の管理（#7）。ApplicationController で include し、すべての画面を既定でログイン必須にする。
# ログインなしで開く画面（ログイン・アカウント作成）は、各コントローラーで skip_before_action :require_login を書く。
# /up は Rails::HealthController（ApplicationController を継承しない）なので、ここの影響を受けない。
module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_login
    helper_method :current_user, :logged_in?
  end

  private

  # セッションの user_id から利用者を探す。削除済みなどで見つからなければ nil（未ログインとして扱う）
  def current_user
    return @current_user if defined?(@current_user)

    @current_user = session[:user_id] && User.find_by(id: session[:user_id])
  end

  def logged_in?
    current_user.present?
  end

  # 未ログインならログイン画面へ。ログイン後に戻るページを redirect_to に付ける
  def require_login
    return if logged_in?

    return_to = login_return_path
    redirect_to(return_to ? login_path(redirect_to: return_to) : login_path)
  end

  # 戻り先は GET のときだけ付ける（POST などの送信先に GET で戻ると壊れたページになるため）。
  # HEAD は GET と同じルートを通るが request.get? は false になるので、HEAD も GET と同じに扱う（Brakeman の VerbConfusion）。
  # トップページ（/）は付けない（ログイン後は root に戻るので同じ）
  def login_return_path
    return unless request.get? || request.head?
    return if request.fullpath == root_path

    request.fullpath
  end

  # ログイン済みでログイン・アカウント作成を開いたら root へ（#13 で録音一覧に変える）
  def redirect_if_logged_in
    redirect_to root_path if logged_in?
  end

  # ログインする。セッション固定攻撃を防ぐため、ログイン状態にする前にセッションを作り直す
  def log_in(user)
    reset_session
    session[:user_id] = user.id
    @current_user = user
  end

  def log_out
    reset_session
    @current_user = nil
  end

  # 戻り先として使ってよいか（オープンリダイレクト対策）。自分のサイトの中のパスだけ許す
  def safe_redirect_path?(path)
    # 1. 空や文字列でないもの（redirect_to[]=… の配列など）
    return false if path.blank? || !path.is_a?(String)
    # 2. //evil.com はほかのサイトへの URL になる
    return false if path.start_with?("//")
    # 追加：ブラウザは /\evil.com を //evil.com と同じに扱う。改行などの制御文字も拒否する
    return false if path.include?("\\") || path.match?(/[[:cntrl:]]/)

    # 3. URL として読めて、scheme（https: など）と host がないこと
    uri = URI.parse(path)
    return false if uri.scheme || uri.host

    # 4. / で始まること
    path.start_with?("/")
  rescue URI::InvalidURIError
    false
  end
end
