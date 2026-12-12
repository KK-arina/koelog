require "test_helper"

class HomeControllerTest < ActionDispatch::IntegrationTest
  test "トップページにロゴとメニューが表示される" do
    get root_path

    assert_response :success
    assert_select "header a[href=?]", root_path, text: /KoeLog/
    # PC のメニュー：まだ画面がないので、4つとも押せない表示
    assert_select "nav[aria-label=?] span[role=link][aria-disabled=true]", "メインメニュー", count: 4
    assert_select "nav[aria-label=?] a", "メインメニュー", count: 0
  end

  test "スマホのメニューは閉じた状態で表示され、開閉ボタンと結び付いている" do
    get root_path

    assert_select "button[aria-controls=mobile-menu][aria-expanded=false][aria-label=?]", "メニューを開く"
    assert_select "#mobile-menu[hidden]" do
      assert_select "span[role=link][aria-disabled=true]", count: 4
      assert_select "button[aria-label=?]", "メニューを閉じる"
    end
  end

  test "トーストの領域は aria-live=polite で、フラッシュがなければ空" do
    get root_path

    assert_select "#toasts[role=status][aria-live=polite]"
    assert_select "#toasts [data-controller=toast]", count: 0
  end
end
