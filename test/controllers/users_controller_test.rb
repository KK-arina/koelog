require "test_helper"

# アカウント作成（#6）。許可リストの確認は User の検証（#5）に任せているので、
# ここでは「画面にどう出るか」と「作成後にログインした状態になるか」を確かめる
class UsersControllerTest < ActionDispatch::IntegrationTest
  VALID_PARAMS = { name: "新しい人", email: "new-user@example.com", password: "password123", password_confirmation: "password123" }.freeze

  def post_signup(**overrides)
    post signup_path, params: { user: VALID_PARAMS.merge(overrides) }
  end

  test "アカウント作成の画面に、4つの入力欄と送信先 /signup と、ログイン画面へのリンクがある" do
    get signup_path

    assert_response :success
    assert_select "title", "アカウント作成 | KoeLog"
    assert_select "form[action=?][method=post]", signup_path do
      assert_select "input[type=text][name=?][required]", "user[name]"
      assert_select "input[type=email][name=?][required][autocomplete=email]", "user[email]"
      assert_select "input[type=password][name=?][required][autocomplete=new-password]", "user[password]"
      assert_select "input[type=password][name=?][required][autocomplete=new-password]", "user[password_confirmation]"
    end
    assert_select "#user_email_hint", "許可されたメールアドレスだけ登録できます"
    assert_select "[role=alert]", count: 0
    assert_select "a[href=?]", login_path, text: "ログインはこちら"
  end

  test "許可したメールなら、アカウントを作ってログインした状態で録音一覧へ移る" do
    with_allowed_emails("new-user@example.com") do
      assert_difference("User.count", 1) { post_signup }
    end

    user = User.find_by!(email: "new-user@example.com")
    assert_equal user.id, session[:user_id]
    assert user.authenticate("password123")
    assert_redirected_to recordings_path

    follow_redirect!
    assert_response :success
    assert_select "#toasts", text: /アカウントを作成しました/
  end

  test "メールの大文字と前後の空白は、小文字にしてから許可リストと比べて保存する" do
    with_allowed_emails("new-user@example.com") do
      assert_difference("User.count", 1) { post_signup(email: "  New-User@Example.COM ") }
    end

    assert User.exists?(email: "new-user@example.com")
  end

  # テスト環境は CSRF の確認が切ってあり、画面を開いてもセッションが作られない（セッション ID が空のまま）。
  # そこでこのテストだけ CSRF の確認を入れ、画面のトークンを付けて送る（本番と同じ流れ）
  test "作成後はセッションを作り直す（セッション固定攻撃の対策）" do
    with_forgery_protection do
      get signup_path
      old_session_id = session.id.to_s
      assert_predicate old_session_id, :present?

      token = css_select("input[name=authenticity_token]").first["value"]
      with_allowed_emails("new-user@example.com") do
        post signup_path, params: { authenticity_token: token, user: VALID_PARAMS }
      end

      assert_redirected_to recordings_path
      assert_not_equal old_session_id, session.id.to_s
    end
  end

  test "許可していないメールは作らず、上の帯とメール欄にエラーを出す（許可リストの中身は出さない）" do
    with_allowed_emails("only-me@example.com") do
      assert_no_difference("User.count") { post_signup }
    end

    assert_response :unprocessable_content
    assert_nil session[:user_id]
    assert_select "[role=alert]", "このメールアドレスでは登録できません。"
    assert_select "input#user_email[aria-invalid=true][aria-describedby=?]", "user_email_hint user_email_error"
    assert_select "#user_email_error", "メールアドレスは登録が許可されていません"
    assert_select ".field_with_errors", count: 0
    assert_not_includes response.body, "only-me@example.com"
  end

  test "ALLOWED_EMAILS が空なら、だれも作れない" do
    with_allowed_emails("") do
      assert_no_difference("User.count") { post_signup }
    end

    assert_response :unprocessable_content
    assert_select "[role=alert]", "このメールアドレスでは登録できません。"
  end

  test "パスワードがないときは作らず、「入力内容を確認してください。」とパスワード欄のエラーを出す" do
    with_allowed_emails("new-user@example.com") do
      assert_no_difference("User.count") { post_signup(password: "", password_confirmation: "") }
    end

    assert_response :unprocessable_content
    assert_nil session[:user_id]
    assert_select "[role=alert]", "入力内容を確認してください。"
    assert_select "input#user_password[aria-invalid=true]"
    assert_select "#user_password_error", /パスワード/
    assert_select "input#user_email[aria-invalid]", count: 0
  end

  test "確認用のパスワードが違うときは、確認欄にエラーを出し、パスワードは画面に戻さない" do
    with_allowed_emails("new-user@example.com") do
      assert_no_difference("User.count") { post_signup(password_confirmation: "different123") }
    end

    assert_response :unprocessable_content
    assert_select "#user_password_confirmation_error", /一致しません/
    assert_select "input[name=?][value=?]", "user[name]", "新しい人"
    assert_select "input[name=?][value]", "user[password]", count: 0
    assert_select "input[name=?][value]", "user[password_confirmation]", count: 0
  end

  test "user の形が違う送信は 400 にする" do
    post signup_path, params: { user: "x" }

    assert_response :bad_request
  end

  test "ログイン済みでアカウント作成を開くと、録音一覧へ移る" do
    log_in_as(users(:mahi))

    get signup_path
    assert_redirected_to recordings_path
  end

  test "ログイン済みでアカウント作成を送っても、作らずに録音一覧へ移る" do
    log_in_as(users(:mahi))

    with_allowed_emails("new-user@example.com") do
      assert_no_difference("User.count") { post_signup }
    end
    assert_redirected_to recordings_path
  end
end
