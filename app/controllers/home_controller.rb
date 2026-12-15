# 仮のトップページ（#3）。
# 未ログインのときは Authentication#require_login でログイン画面へ移る（#7）。
# #13 で、ログイン済みなら録音一覧へ移す処理に変える。
class HomeController < ApplicationController
  def index
  end
end
