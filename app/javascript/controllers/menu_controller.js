import { Controller } from "@hotwired/stimulus"

// 768px 未満のハンバーガーメニュー。
// 開く・閉じる（✕・背景のクリック・Esc）と、開閉ボタンの aria-expanded の切り替えを行う。
export default class extends Controller {
  static targets = ["button", "panel", "close"]

  connect() {
    // Turbo がページをキャッシュする前に閉じる（「戻る」で開いたまま表示されないように）
    this.hideBeforeCache = () => this.hide()
    document.addEventListener("turbo:before-cache", this.hideBeforeCache)

    // 開いたまま画面を 768px 以上に広げたら閉じる（PC 幅ではメニューが見えないため）
    this.wideScreen = window.matchMedia("(min-width: 768px)")
    this.hideOnWide = (event) => { if (event.matches) this.hide() }
    this.wideScreen.addEventListener("change", this.hideOnWide)
  }

  disconnect() {
    document.removeEventListener("turbo:before-cache", this.hideBeforeCache)
    this.wideScreen.removeEventListener("change", this.hideOnWide)
  }

  open() {
    this.panelTarget.hidden = false
    this.buttonTarget.setAttribute("aria-expanded", "true")
    this.closeTarget.focus()
  }

  // ✕・背景・Esc で閉じたときは、フォーカスを開閉ボタンに戻す
  close() {
    if (this.panelTarget.hidden) return

    this.hide()
    this.buttonTarget.focus()
  }

  hide() {
    this.panelTarget.hidden = true
    this.buttonTarget.setAttribute("aria-expanded", "false")
  }
}
