require "test_helper"

# ブラウザやクローラーは、ページのアイコン指定とは別に /favicon.ico を取りに来る。
# public に置いておき、404（本番ログの RoutingError）にしない
class StaticFilesTest < ActionDispatch::IntegrationTest
  test "/favicon.ico を返す" do
    get "/favicon.ico"
    assert_response :success
  end
end
