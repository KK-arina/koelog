import { Controller } from "@hotwired/stimulus"

// トーストを閉じる。dismissAfter（ミリ秒）が 0 より大きければ、その時間がたつと自動で閉じる。
// エラー（alert）は 0 にして、読み終わるまで残す。
export default class extends Controller {
  static values = { dismissAfter: Number }

  connect() {
    if (this.dismissAfterValue > 0) {
      this.timer = setTimeout(() => this.dismiss(), this.dismissAfterValue)
    }
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  dismiss() {
    this.element.remove()
  }
}
