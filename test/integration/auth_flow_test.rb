require "test_helper"

# アカウント作成からログアウト・ログインまでを、画面と同じ順番で通しで確かめる（#9）。
# ほかのテストはフィクスチャの利用者でログインするので、
# 「画面から作ったアカウントで、そのままログインできるか」はここで確かめる
class AuthFlowTest < ActionDispatch::IntegrationTest
  PASSWORD = "flow-test-pass-9"

  test "画面から作ったアカウントで、ログアウトしたあと、もう一度ログインできる" do
    with_allowed_emails("flow@example.com") do
      # 1. アカウントを作る（大文字と前後の空白は、小文字にしてから保存される）
      assert_difference -> { User.count }, 1 do
        post signup_path, params: { user: { name: "通しテスト", email: " Flow@Example.com ", password: PASSWORD, password_confirmation: PASSWORD } }
      end
      assert_redirected_to recordings_path
      assert User.exists?(email: "flow@example.com")

      # 作成後はログインした状態
      get recordings_path
      assert_response :success

      # 2. ログアウトすると、トップページはログイン画面へ移る
      delete logout_path
      assert_response :see_other
      assert_redirected_to login_path
      get root_path
      assert_redirected_to login_path

      # 3. 作ったときと違う書き方のメールでも、同じパスワードでログインできる
      post login_path, params: { session: { email: "FLOW@example.com", password: PASSWORD } }
      assert_redirected_to recordings_path
      get recordings_path
      assert_response :success

      # 4. もう一度ログアウトする
      delete logout_path
      assert_redirected_to login_path
      get root_path
      assert_redirected_to login_path
    end
  end
end
