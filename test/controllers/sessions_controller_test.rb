require "test_helper"

# ログイン・ログアウト（#7）。フィクスチャの users(:mahi) は mahi@example.com / password123
class SessionsControllerTest < ActionDispatch::IntegrationTest
  LOGIN_FAILED = "メールアドレスまたはパスワードが違います".freeze

  def post_login(email: "mahi@example.com", password: FIXTURE_PASSWORD, **extra)
    post login_path, params: { session: { email: email, password: password } }.merge(extra)
  end

  test "ログイン画面に、メール・パスワードの欄と送信先 /login と、アカウント作成へのリンクがある" do
    get login_path

    assert_response :success
    assert_select "title", "ログイン | KoeLog"
    assert_select "form[action=?][method=post]", login_path do
      assert_select "input[type=email][name=?][required][autocomplete=username]", "session[email]"
      assert_select "input[type=password][name=?][required][autocomplete=current-password]", "session[password]"
      assert_select "input[name=redirect_to]", count: 0
    end
    assert_select "label[for=session_email]", "メールアドレス*"
    assert_select "[role=alert]", count: 0
    assert_select "a[href=?]", signup_path, text: "アカウントを作成"
  end

  test "正しいメールとパスワードなら、ログインして録音一覧へ移る" do
    post_login

    assert_equal users(:mahi).id, session[:user_id]
    assert_redirected_to recordings_path

    follow_redirect!
    assert_response :success
    assert_select "#toasts", text: /ログインしました/
  end

  test "メールの大文字と前後の空白は、小文字にしてから探す" do
    post_login(email: "  MAHI@Example.COM ")

    assert_equal users(:mahi).id, session[:user_id]
    assert_redirected_to recordings_path
  end

  test "パスワードが違うときは 422 で、どちらが違うかは言わず、メールは残してパスワードは戻さない" do
    post_login(password: "wrong-password")

    assert_response :unprocessable_content
    assert_nil session[:user_id]
    assert_select "[role=alert]", LOGIN_FAILED
    assert_select "input[name=?][value=?]", "session[email]", "mahi@example.com"
    assert_select "input[name=?][value]", "session[password]", count: 0
    # 欄ごとのエラーは付けない（付けると、どちらが違うかが分かってしまう）
    assert_select "input[aria-invalid]", count: 0
  end

  test "登録されていないメールでも、パスワード違いと同じ文言を出す" do
    post_login(email: "nobody@example.com")

    assert_response :unprocessable_content
    assert_nil session[:user_id]
    assert_select "[role=alert]", LOGIN_FAILED
  end

  test "パスワードのないアカウント（Google だけで作った）は、メールとパスワードではログインできない" do
    post_login(email: "google-only@example.com", password: "anything123")

    assert_response :unprocessable_content
    assert_nil session[:user_id]
    assert_select "[role=alert]", LOGIN_FAILED
  end

  test "パスワードが空なら、ログインできない" do
    post_login(password: "")

    assert_response :unprocessable_content
    assert_nil session[:user_id]
    assert_select "[role=alert]", LOGIN_FAILED
  end

  test "72バイトを超えるパスワードでも、500 にならず 422 になる" do
    too_long = "あ" * 25 # 75バイト

    post_login(password: too_long)
    assert_response :unprocessable_content

    post_login(email: "nobody@example.com", password: too_long)
    assert_response :unprocessable_content
  end

  test "session の形が違う送信は 400 にする" do
    post login_path, params: { session: "x" }

    assert_response :bad_request
  end

  # テスト環境は CSRF の確認が切ってあり、画面を開いてもセッションが作られないため、このテストだけ確認を入れる
  test "ログインのときはセッションを作り直す（セッション固定攻撃の対策）" do
    with_forgery_protection do
      get login_path
      old_session_id = session.id.to_s
      assert_predicate old_session_id, :present?

      token = css_select("input[name=authenticity_token]").first["value"]
      post login_path, params: { authenticity_token: token, session: { email: "mahi@example.com", password: FIXTURE_PASSWORD } }

      assert_redirected_to recordings_path
      assert_not_equal old_session_id, session.id.to_s
    end
  end

  test "redirect_to があれば、フォームで運び、ログイン後にそのページへ戻る" do
    get login_path(redirect_to: "/recordings/12?tab=segments")
    assert_select "input[type=hidden][name=redirect_to][value=?]", "/recordings/12?tab=segments"

    post_login(redirect_to: "/recordings/12?tab=segments")
    assert_redirected_to "/recordings/12?tab=segments"
  end

  test "ログインに失敗しても、redirect_to はフォームに残る" do
    post_login(password: "wrong-password", redirect_to: "/recordings/12")

    assert_response :unprocessable_content
    assert_select "input[type=hidden][name=redirect_to][value=?]", "/recordings/12"
  end

  test "ほかのサイトへの redirect_to は使わず、録音一覧へ移る（オープンリダイレクト対策）" do
    # "/recordings 12" は空白があるので URI.parse が例外を出す（rescue URI::InvalidURIError の道を通す）
    [ "https://evil.example.com/", "//evil.example.com", "/\\evil.example.com", "javascript:alert(1)", "/recordings 12", "recordings", "/recordings\nSet-Cookie: x=1", "" ].each do |unsafe|
      post_login(redirect_to: unsafe)
      assert_redirected_to recordings_path, "#{unsafe.inspect} は使ってはいけない"
      delete logout_path
    end
  end

  test "ほかのサイトへの redirect_to は、ログイン画面のフォームにも入れない" do
    get login_path(redirect_to: "//evil.example.com")

    assert_response :success
    assert_select "input[name=redirect_to]", count: 0
  end

  test "redirect_to が配列なら使わない" do
    post_login(redirect_to: Array("/recordings/12"))

    assert_redirected_to recordings_path
  end

  test "ログイン済みでログイン画面を開くと、録音一覧へ移る" do
    log_in_as(users(:mahi))

    get login_path
    assert_redirected_to recordings_path
  end

  test "ログイン済みでログインを送っても、録音一覧へ移る" do
    log_in_as(users(:mahi))

    post_login(email: "google-only@example.com", password: "anything123")
    assert_redirected_to recordings_path
    assert_equal users(:mahi).id, session[:user_id]
  end

  test "ログアウトすると、セッションを消して 303 でログイン画面へ移る" do
    log_in_as(users(:mahi))

    delete logout_path
    assert_nil session[:user_id]
    assert_response :see_other
    assert_redirected_to login_path

    follow_redirect!
    assert_select "#toasts", text: /ログアウトしました/

    get root_path
    assert_redirected_to login_path
  end

  test "ログインしていなくても、ログアウトはログイン画面へ移るだけ" do
    delete logout_path

    assert_response :see_other
    assert_redirected_to login_path
  end
end
