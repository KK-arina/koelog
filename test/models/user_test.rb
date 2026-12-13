require "test_helper"

class UserTest < ActiveSupport::TestCase
  ALLOWED = "mahi@example.com,new@example.com"

  def build_user(**attrs)
    User.new({ name: "新しい人", email: "new@example.com", password: "password123", password_confirmation: "password123" }.merge(attrs))
  end

  # --- 作成・パスワードのハッシュ化 ---

  test "許可したメールなら /signup の条件で作れ、パスワードはハッシュ化して保存される" do
    with_allowed_emails(ALLOWED) do
      user = build_user
      assert user.save(context: :signup)
      assert user.password_digest.start_with?("$2a$")
      assert_not_includes user.password_digest, "password123"
      assert_equal user, user.authenticate("password123")
      assert_not user.authenticate("wrong-password")
    end
  end

  test "context なし（Google で作るとき）はパスワードなしで作れる" do
    with_allowed_emails(ALLOWED) do
      user = build_user(password: nil, password_confirmation: nil)
      assert user.save
      assert_nil user.reload.password_digest
    end
  end

  test "パスワード再設定のトークンの機能は付けない" do
    assert_not_respond_to users(:mahi), :password_reset_token
    assert_not_respond_to User, :find_by_password_reset_token
  end

  # --- name ---

  test "name は必須で、50文字まで" do
    assert_not build_user(name: "").valid?
    user = build_user(name: "あ" * 51)
    user.valid?
    assert user.errors.of_kind?(:name, :too_long)
    user = build_user(name: "あ" * 50)
    user.valid?
    assert_not user.errors.of_kind?(:name, :too_long)
  end

  # --- email ---

  test "email は保存前と find_by で、前後の空白を除いて小文字にする" do
    assert_equal "new@example.com", build_user(email: "  New@Example.COM ").email
    assert_equal users(:mahi), User.find_by(email: " MAHI@Example.com ")
  end

  test "email は必須・形式・255文字まで" do
    with_allowed_emails(ALLOWED) do
      user = build_user(email: "")
      user.valid?
      assert user.errors.of_kind?(:email, :blank)

      user = build_user(email: "not-an-email")
      user.valid?
      assert user.errors.of_kind?(:email, :invalid)

      user = build_user(email: "#{"a" * 244}@example.com")
      user.valid?
      assert user.errors.of_kind?(:email, :too_long)
    end
  end

  test "大文字と小文字の違いだけでは、同じメールのアカウントを作れない" do
    with_allowed_emails(ALLOWED) do
      user = build_user(email: "MAHI@Example.com")
      assert_not user.valid?(:signup)
      assert user.errors.of_kind?(:email, :taken)
    end
  end

  # --- ALLOWED_EMAILS ---

  test "ALLOWED_EMAILS に入っていないメールでは作れない" do
    with_allowed_emails("someone@example.com") do
      user = build_user
      assert_not user.valid?(:signup)
      assert user.errors.of_kind?(:email, :not_allowed)
    end
  end

  test "ALLOWED_EMAILS が空・未設定なら誰も作れない" do
    [ "", nil ].each do |value|
      with_allowed_emails(value) do
        user = build_user
        assert_not user.valid?(:signup)
        assert user.errors.of_kind?(:email, :not_allowed)
      end
    end
  end

  test "許可リストはメールが変わるときだけ調べる（外したあとも名前は変えられる）" do
    with_allowed_emails("") do
      user = users(:mahi)
      assert user.update(name: "新しい名前")
      assert_not user.update(email: "other@example.com")
      assert user.errors.of_kind?(:email, :not_allowed)
    end
  end

  # --- password ---

  test "/signup とパスワードの変更では、パスワードは必須" do
    with_allowed_emails(ALLOWED) do
      user = build_user(password: nil, password_confirmation: nil)
      assert_not user.valid?(:signup)
      assert user.errors.of_kind?(:password, :blank)
    end

    user = users(:google_only)
    assert_not user.valid?(:password_change)
    assert user.errors.of_kind?(:password, :blank)
  end

  test "パスワードは8文字以上" do
    with_allowed_emails(ALLOWED) do
      user = build_user(password: "a" * 7, password_confirmation: "a" * 7)
      assert_not user.valid?(:signup)
      assert user.errors.of_kind?(:password, :too_short)

      user = build_user(password: "a" * 8, password_confirmation: "a" * 8)
      assert user.valid?(:signup)
    end
  end

  test "パスワードは72バイトまで（日本語は1文字3バイト）" do
    with_allowed_emails(ALLOWED) do
      [ "a" * 72, "あ" * 24 ].each do |password|
        assert build_user(password: password, password_confirmation: password).valid?(:signup), password
      end

      [ "a" * 73, "あ" * 25 ].each do |password|
        user = build_user(password: password, password_confirmation: password)
        assert_not user.valid?(:signup), password
        assert user.errors.of_kind?(:password, :password_too_long), password
      end
    end
  end

  test "パスワードの確認用が違うと保存できない" do
    with_allowed_emails(ALLOWED) do
      user = build_user(password_confirmation: "different123")
      assert_not user.valid?(:signup)
      assert user.errors.of_kind?(:password_confirmation, :confirmation)
    end
  end

  test "パスワードを入れない保存では、パスワードを調べない" do
    assert users(:mahi).update(name: "名前だけ変える")
    assert users(:google_only).update(name: "名前だけ変える")
  end

  # --- login_methods_count・関連 ---

  test "login_methods_count はパスワードの有無と連携の数の合計" do
    assert_equal 3, users(:mahi).login_methods_count
    assert_equal 1, users(:google_only).login_methods_count
    assert_equal 1, build_user.login_methods_count
  end

  test "ユーザーを削除すると、連携も削除される" do
    assert_difference("UserIdentity.count", -2) do
      users(:mahi).destroy
    end
  end
end
