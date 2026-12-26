# / を開いたときの振り分け。画面は持たない。
# 未ログインのときは Authentication#require_login でログイン画面へ移る（#7）。ログイン済みなら録音一覧へ移す（#13）
class HomeController < ApplicationController
  def index
    # トーストの文を、移った先でも出す
    flash.keep
    redirect_to recordings_path
  end
end
