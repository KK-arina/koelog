require "test_helper"

class HomeControllerTest < ActionDispatch::IntegrationTest
  test "未ログインでトップページを開くと、戻り先を付けずにログイン画面へ移る" do
    get root_path

    assert_redirected_to login_path
  end

  test "ログイン済みでトップページを開くと、録音一覧へ移り、トーストの文も届く" do
    log_in_as(users(:mahi))
    get root_path
    assert_redirected_to recordings_path

    follow_redirect!
    assert_select "#toasts", text: /ログインしました/
  end

  test "未ログインのヘッダーはロゴだけで、メニューとハンバーガーを出さない" do
    get login_path

    assert_response :success
    assert_select "header a[href=?]", root_path, text: /KoeLog/
    assert_select "header nav", count: 0
    # menu コントローラーも付けない（panel がないのに動くとエラーになるため）
    assert_select "header[data-controller]", count: 0
    assert_select "button[aria-controls=mobile-menu]", count: 0
    assert_select "#mobile-menu", count: 0
  end

  test "ログイン後の画面には、ロゴとメニューがあり、ログアウトは DELETE のボタン" do
    log_in_as(users(:mahi))
    get recordings_path

    assert_response :success
    assert_select "header a[href=?]", root_path, text: /KoeLog/
    assert_select "nav[aria-label=?]", "メインメニュー" do
      # 設定は、まだ画面がないので押せない表示
      assert_select "span[role=link][aria-disabled=true]", count: 1
      assert_select "a", count: 2
      assert_select "a[href=?]", new_recording_path, text: "アップロード"
      assert_select "a[aria-current=page][href=?]", recordings_path, text: "録音一覧"
      assert_select "form[action=?][method=post]", logout_path do
        assert_select "input[name=_method][value=delete]"
        assert_select "button", "ログアウト"
      end
    end
  end

  test "スマホのメニューは閉じた状態で表示され、開閉ボタンと結び付いている" do
    log_in_as(users(:mahi))
    get recordings_path

    assert_select "header[data-controller=menu]"
    assert_select "button[aria-controls=mobile-menu][aria-expanded=false][aria-label=?]", "メニューを開く"
    assert_select "#mobile-menu[hidden]" do
      assert_select "span[role=link][aria-disabled=true]", count: 1
      assert_select "a[href=?]", new_recording_path, text: "アップロード"
      assert_select "a[href=?]", recordings_path, text: "録音一覧"
      assert_select "form[action=?] button", logout_path, text: "ログアウト"
      assert_select "button[aria-label=?]", "メニューを閉じる"
    end
  end

  test "トーストの領域は aria-live=polite で、フラッシュがなければ空" do
    get login_path

    assert_select "#toasts[role=status][aria-live=polite]"
    assert_select "#toasts [data-controller=toast]", count: 0
  end
end
