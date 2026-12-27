require "test_helper"

class ApplicationHelperTest < ActionView::TestCase
  test "メニューは4項目で、録音一覧・アップロードはリンク、設定は、まだ画面がないので押せない表示" do
    assert_equal [ "録音一覧", "アップロード", "設定", "ログアウト" ], header_nav_items.map { |item| item[:label] }

    assert_equal [ recordings_path, new_recording_path, nil, logout_path ], header_nav_items.map { |item| item[:path] }

    html = header_nav_link(header_nav_items.third, base_class: "text-sm")
    assert_includes html, 'aria-disabled="true"'
    assert_not_includes html, "<a "
  end

  test "ログアウトはリンクではなく、DELETE /logout のボタンを赤で表示する" do
    item = header_nav_items.find { |nav_item| nav_item[:label] == "ログアウト" }
    html = header_nav_link(item, base_class: "text-sm")

    assert_includes html, 'action="/logout"'
    assert_includes html, 'name="_method" value="delete"'
    assert_includes html, "<button"
    assert_includes html, "text-red-700"
    assert_not_includes html, "<a "
    assert_not_includes html, "aria-disabled"
  end

  test "path がある項目はリンクになり、今のページなら aria-current=page が付く" do
    define_singleton_method(:current_page?) { |_path| true }
    html = header_nav_link({ label: "録音一覧", path: "/recordings" }, base_class: "text-sm")

    assert_includes html, 'href="/recordings"'
    assert_includes html, 'aria-current="page"'
    assert_not_includes html, "aria-disabled"
  end

  test "今のページでなければ aria-current は付かない" do
    define_singleton_method(:current_page?) { |_path| false }
    html = header_nav_link({ label: "設定", path: "/settings" }, base_class: "text-sm")

    assert_includes html, 'href="/settings"'
    assert_not_includes html, "aria-current"
  end

  test "notice のトーストは4秒で自動で閉じる" do
    controller.flash[:notice] = "保存しました"
    render partial: "layouts/flash"

    assert_select "#toasts[aria-live=polite] [data-controller=toast][data-toast-dismiss-after-value='4000']", text: /保存しました/
  end

  test "alert のトーストは自動で閉じず、赤で表示する" do
    controller.flash[:alert] = "保存できませんでした"
    render partial: "layouts/flash"

    assert_select "[data-controller=toast].bg-red-700[data-toast-dismiss-after-value='0']", text: /保存できませんでした/
  end
end
