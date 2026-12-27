module ApplicationHelper
  # ヘッダーのメニュー（PC の横並びとスマホのハンバーガーメニューで共通）。ログイン中だけ表示する。
  # path が nil の項目は、まだ画面がないので押せない表示にする。
  # 画面を作る ISSUE で path を入れる：設定 #34
  def header_nav_items
    [
      { label: "録音一覧", path: recordings_path },
      { label: "アップロード", path: new_recording_path },
      { label: "設定", path: nil },
      # ログアウトは状態を変える操作なので、リンク（GET）ではなく DELETE のボタンにする（#7）
      { label: "ログアウト", path: logout_path, method: :delete, danger: true }
    ]
  end

  # メニューの1項目。path がなければ押せない表示（aria-disabled）、method があればボタン、それ以外はリンクにする
  def header_nav_link(item, base_class:)
    if item[:path].nil?
      return tag.span(item[:label], class: "#{base_class} cursor-not-allowed text-slate-400",
                                    role: "link", aria: { disabled: "true" }, title: "準備中")
    end

    if item[:method]
      return button_to item[:label], item[:path], method: item[:method],
                                                  class: "#{base_class} w-full cursor-pointer text-left #{header_nav_color(item, current: false)}"
    end

    current = current_page?(item[:path])
    link_to item[:label], item[:path], class: "#{base_class} #{header_nav_color(item, current: current)}", aria: { current: (current ? "page" : nil) }
  end

  private

  def header_nav_color(item, current:)
    if current
      "font-bold text-brand"
    elsif item[:danger]
      "text-red-700 hover:text-red-800"
    else
      "text-slate-600 hover:text-brand"
    end
  end
end
