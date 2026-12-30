import { Controller } from "@hotwired/stimulus"

// 送り直しまでの待ち時間（ミリ秒）。全部だめなら止めて、ボタンを押せば続きから送れるようにする
const RETRY_DELAYS = [1000, 2000, 4000, 8000, 16000]
// 1回分（8MB）がこの時間で終わらなければ、切れたとみなす
const TIMEOUT = 10 * 60 * 1000

// 終わるまでの目安。Groq の無料枠では、10分ごとの音声を1時間に6個・1日に24個まで送れる（README の「無料枠の制約と対策」）
const CHUNK_SECONDS = 600
// 最後の残りがこれより短ければ、前のチャンクに足す（app/models/audio_splitter.rb の MIN_LAST_SECONDS とそろえる）
const MIN_LAST_SECONDS = 1
const CHUNKS_PER_HOUR = 6
const CHUNKS_PER_DAY = 24
// 長さを読めないときに、サイズから概算するための1秒あたりのバイト数（VP-20 の MP3 128kbps と、WAV 22.05kHz・16bit・ステレオ）
const BYTES_PER_SECOND = { mp3: 16000, wav: 88200 }
// 長さがこの時間（ミリ秒）で読めなければ、サイズから概算する
const DURATION_TIMEOUT = 10 * 1000

// 無料枠が空くのを待つ時間（時間単位）。1時間分の6個は待たずに送れるので、そこまでは 0
function waitHours(seconds) {
  // 2個目からのチャンクの数
  const waiting = Math.max(Math.floor((seconds - MIN_LAST_SECONDS) / CHUNK_SECONDS), 0)
  return Math.floor(waiting / CHUNKS_PER_DAY) * 24 + Math.floor((waiting % CHUNKS_PER_DAY) / CHUNKS_PER_HOUR)
}

// 録音のアップロード（#14）。
// 1. ファイルを選んだとき、形式とサイズを確かめる（同じ確認をサーバーでも行う）
// 2. 送信ボタンで、音声を 8MB ずつ順番に送り、進捗を出す。Turbo のフォーム送信（fetch）では進捗が取れないので XMLHttpRequest を使う
// 3. 送り終えたらトークンを入れて、タイトルなどのフォームをいつもどおり Turbo で送る
export default class extends Controller {
  static targets = [ "amount", "bar", "chosen", "drop", "error", "estimate", "file", "fill", "name", "note", "percent", "progress", "size", "submit", "title", "token" ]
  static values = { url: String, maxBytes: Number, chunkBytes: Number, extensions: Array, messages: Object }

  connect() {
    this.defaultNote = this.noteTarget.textContent
  }

  disconnect() {
    this.stop()
  }

  // --- ファイルを選ぶ ---

  choose() {
    const file = this.fileTarget.files[0]
    // 選ぶ画面で「キャンセル」を押すと空になる。前に選んだものは使わない
    this.reset()
    if (!file) return

    const problem = this.problemWith(file)
    if (problem) {
      this.fileTarget.value = ""
      return this.showError(problem)
    }

    this.file = file
    this.nameTarget.textContent = file.name
    this.sizeTarget.textContent = this.fileSize(file.size)
    this.chosenTarget.hidden = false
    this.fillTitle(file.name)
    this.estimate(file)
  }

  dragOver(event) {
    event.preventDefault()
    if (!this.sending) this.dropTarget.dataset.over = ""
  }

  dragLeave() {
    delete this.dropTarget.dataset.over
  }

  // preventDefault しないと、ブラウザがファイルを開いてしまう
  drop(event) {
    event.preventDefault()
    this.dragLeave()
    if (this.sending || event.dataTransfer.files.length === 0) return

    this.fileTarget.files = event.dataTransfer.files
    this.choose()
  }

  problemWith(file) {
    const name = file.name.toLowerCase()
    if (!this.extensionsValue.some((extension) => name.endsWith(extension))) return this.messagesValue.invalid_type
    if (file.size === 0) return this.messagesValue.empty
    if (file.size > this.maxBytesValue) return this.messagesValue.too_large
  }

  // 自分で書いたタイトルは変えない。空か、前に自動で入れたままのときだけ、ファイル名（拡張子なし）を入れる
  fillTitle(filename) {
    const current = this.titleTarget.value
    if (current !== "" && current !== this.autoTitle) return

    this.autoTitle = filename.replace(/\.[^.]*$/, "").slice(0, 100)
    this.titleTarget.value = this.autoTitle
  }

  // --- 終わるまでの目安 ---

  // 1時間以上かかるときだけ出す。送信は止めない
  async estimate(file) {
    const seconds = await this.duration(file) || this.roughDuration(file)
    // 長さを読んでいる間に、ほかのファイルに変えたときは出さない
    if (this.file !== file) return

    const hours = waitHours(seconds)
    if (hours < 1) return

    this.estimateTarget.textContent = `終わるまで約${hours}時間かかります。その間、このページと PC を開いたままにしてください。`
    this.estimateTarget.hidden = false
  }

  // ブラウザの audio 要素で長さ（秒）を読む。読めなければ null
  duration(file) {
    return new Promise((resolve) => {
      const audio = document.createElement("audio")
      const url = URL.createObjectURL(file)
      const finish = () => {
        clearTimeout(timer)
        resolve(Number.isFinite(audio.duration) ? audio.duration : null)
        audio.onloadedmetadata = audio.onerror = null
        audio.removeAttribute("src")
        URL.revokeObjectURL(url)
      }
      const timer = setTimeout(finish, DURATION_TIMEOUT)
      audio.onloadedmetadata = audio.onerror = finish
      audio.preload = "metadata"
      audio.src = url
    })
  }

  roughDuration(file) {
    return file.size / BYTES_PER_SECOND[file.name.toLowerCase().endsWith(".wav") ? "wav" : "mp3"]
  }

  // --- 送る ---

  async submit(event) {
    // 音声を送り終えている。ここから先は Turbo に任せる
    if (this.tokenTarget.value) return

    event.preventDefault()
    if (this.sending) return
    if (!this.file) return this.showError("音声ファイルを選んでください")

    this.start()
    try {
      await this.sendFile()
      this.tokenTarget.value = this.token
      this.sizeTarget.textContent = "送信済み"
      this.finish()
      this.element.requestSubmit(this.submitTarget)
    } catch (error) {
      // 画面を移ったときは何もしない
      if (error.name === "AbortError") return
      this.finish()
      this.showError(error.message)
    }
  }

  async sendFile() {
    if (!this.token) {
      const body = JSON.stringify({ audio_upload: { filename: this.file.name, byte_size: this.file.size } })
      const { token } = await this.request("POST", this.urlValue, body, "application/json")
      this.token = token
      this.offset = 0
    }

    while (this.offset < this.file.size) {
      const chunk = this.file.slice(this.offset, this.offset + this.chunkBytesValue)
      const { received } = await this.request("PUT", () => `${this.urlValue}/${this.token}?offset=${this.offset}`, chunk, "application/octet-stream")
      this.offset = received
      this.showProgress(received)
    }
  }

  // 1回送る。通信が切れた・サーバーが一時的に応答しないときは、間をあけて送り直す
  async request(method, url, body, contentType) {
    for (let attempt = 0; ; attempt++) {
      const { status, json } = await this.xhr(method, typeof url === "function" ? url() : url, body, contentType)
      if (this.aborted) throw new DOMException("", "AbortError")

      // 409：受け取り済みの位置とずれている（届いていたのに返事が切れた）。received の続きから送る
      if (json && (status === 200 || status === 201 || status === 409)) {
        this.noteTarget.textContent = this.defaultNote
        return json
      }
      if (status === 401) throw new Error("ログインが切れました。ページを開き直して、もう一度ログインしてください。")
      if (status === 422 && json) {
        this.forget()
        throw new Error(json.error)
      }
      if (status === 404) {
        this.forget()
        throw new Error("サーバーが再起動したため、送った分が消えました。もう一度ボタンを押すと、最初から送り直します。")
      }
      if (status >= 400 && status < 500 && status !== 408 && status !== 429) {
        throw new Error("送信できませんでした。ページを開き直して、もう一度お試しください。")
      }
      if (attempt >= RETRY_DELAYS.length) {
        throw new Error("通信が切れました。もう一度ボタンを押すと、続きから送ります。")
      }

      this.noteTarget.textContent = "通信が切れました。自動で送り直しています…"
      await new Promise((resolve) => { setTimeout(resolve, RETRY_DELAYS[attempt]) })
      if (this.aborted) throw new DOMException("", "AbortError")
    }
  }

  // 失敗しても例外にせず、status 0 で返す
  xhr(method, url, body, contentType) {
    return new Promise((resolve) => {
      const xhr = this.current = new XMLHttpRequest()
      xhr.open(method, url)
      xhr.timeout = TIMEOUT
      xhr.setRequestHeader("Content-Type", contentType)
      xhr.setRequestHeader("Accept", "application/json")
      const csrfToken = document.querySelector("meta[name=csrf-token]")?.content
      if (csrfToken) xhr.setRequestHeader("X-CSRF-Token", csrfToken)
      if (method === "PUT") {
        const start = this.offset
        xhr.upload.onprogress = (event) => this.showProgress(start + event.loaded)
      }
      xhr.onloadend = () => resolve({ status: xhr.status, json: this.parse(xhr.responseText) })
      xhr.send(body)
    })
  }

  parse(text) {
    try {
      return JSON.parse(text)
    } catch {
      return null
    }
  }

  // --- 送信中にページを離れるとき ---

  // ヘッダーのメニューなど、アプリの中の移動（Turbo）
  confirmLeave(event) {
    if (this.sending && !window.confirm("音声を送信しています。中止して移動しますか？")) event.preventDefault()
  }

  // タブを閉じる・再読み込み。文言はブラウザが決める
  warnLeave(event) {
    if (this.sending) event.preventDefault()
  }

  // --- 表示 ---

  start() {
    this.sending = true
    this.aborted = false
    this.errorTarget.textContent = ""
    this.noteTarget.textContent = this.defaultNote
    this.submitLabel = this.submitTarget.textContent
    this.submitTarget.textContent = "送信しています…"
    this.submitTarget.disabled = true
    this.fileTarget.disabled = true
    this.progressTarget.hidden = false
    this.showProgress(this.offset || 0)
  }

  finish() {
    this.sending = false
    this.submitTarget.textContent = this.submitLabel
    this.submitTarget.disabled = false
    this.fileTarget.disabled = false
    this.progressTarget.hidden = true
  }

  stop() {
    this.aborted = true
    this.current?.abort()
    if (this.sending) this.finish()
  }

  reset() {
    this.forget()
    this.file = null
    this.tokenTarget.value = ""
    this.errorTarget.textContent = ""
    this.chosenTarget.hidden = true
    this.estimateTarget.hidden = true
  }

  forget() {
    this.token = null
    this.offset = 0
  }

  showError(message) {
    this.errorTarget.textContent = message
  }

  // 本文のほかにヘッダーなども数えられて、わずかに超えることがあるので、ファイルの大きさまでにする
  showProgress(bytes) {
    const sent = Math.min(bytes, this.file.size)
    const percent = Math.floor((sent * 100) / this.file.size)
    this.percentTarget.textContent = `送信中… ${percent}%`
    this.amountTarget.textContent = `${this.fileSize(sent)} / ${this.fileSize(this.file.size)}`
    this.fillTarget.style.width = `${percent}%`
    this.barTarget.setAttribute("aria-valuenow", percent)
  }

  // 小さいファイルが「0.0MB」にならないよう、0.1MB より小さいときは KB で出す
  fileSize(bytes) {
    const megabytes = bytes / 1024 / 1024
    return megabytes < 0.1 ? `${Math.ceil(bytes / 1024)}KB` : `${megabytes.toFixed(1)}MB`
  }
}
