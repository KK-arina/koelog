module ApplicationHelper
  # ヘッダーのメニュー（PC の横並びとスマホのハンバーガーメニューで共通）。
  # path が nil の項目は、まだ画面がないので押せない表示にする。
  # 画面を作る ISSUE で path を入れる：録音一覧 #13・アップロード #14・設定 #34・ログアウト #7（DELETE の button_to にする）
  def header_nav_items
    [
      { label: "録音一覧", path: nil },
      { label: "アップロード", path: nil },
      { label: "設定", path: nil },
      { label: "ログアウト", path: nil, danger: true }
    ]
  end

  # メニューの1項目。path があればリンク、なければ押せない表示（aria-disabled）にする
  def header_nav_link(item, base_class:)
    if item[:path].nil?
      return tag.span(item[:label], class: "#{base_class} cursor-not-allowed text-slate-400",
                                    role: "link", aria: { disabled: "true" }, title: "準備中")
    end

    current = current_page?(item[:path])
    color =
      if current
        "font-bold text-brand"
      elsif item[:danger]
        "text-red-700"
      else
        "text-slate-600 hover:text-brand"
      end
    link_to item[:label], item[:path], class: "#{base_class} #{color}", aria: { current: (current ? "page" : nil) }
  end
end
