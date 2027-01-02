# KoeLog ISSUE一覧とストーリーポイント（全機能）

> 自分用のアプリなので、MVP と本リリースに分けず、**使いたい機能をすべて1つの計画で作ります。**<br>
> 登録できるのは自分が許可したアカウントだけです（LP・利用規約・プライバシーポリシー・パスワード再設定は作りません）。

<br>

## 前提

<br>

| 項目 | 内容 |
|:---|:---|
| 1週間の開発時間 | 40時間（平日 4〜5時間 × 5日・休日 8〜10時間 × 2日）※HabitFlow と同じ想定。週の時間が決まったら、週の割り振りだけ見直す（SP の合計は変わらない） |
| 見積もり | 1SP = 約2時間 / 週 20SP |
| 期間 | 8週間（Week 1〜8）・62 ISSUE・総 160SP |
| 開始日 / 完了予定日 | 決定後に記入 |
| 管理 | GitHub（Issue・ブランチ・PR）・GitHub Projects の週ごとの看板（Week 1〜Week 8） |
| 完了の判定 | 外部のレビューには出さない。HabitFlow と同じく **① 自動テストがすべて通る ② 実際の画面での操作チェックがすべて OK** の2つを満たしたら完了 |
| 途中で使い始める時期 | Week 4 の終わりで「アップロード → 文字起こし → コピー」が一通り動く。ここから自分の会議で使い始め、Week 5 以降の機能を足していく |

<br>

## 各 ISSUE の完了の判定

<br>

1. `docker compose exec web bin/rails test` が **0 failures / 0 errors / 0 skips**<br>
2. その ISSUE で触った画面を、ブラウザで実際に操作して確認（確認した項目を PR 本文のチェックリストに残す）<br>
3. 新しく足したテストは、修正前のコードで失敗することを `git stash` で確かめてから信じる<br>
4. 確認できたら PR を main にマージ（自分でレビューしてマージ）

<br>

## 全 ISSUE 共通のルール（HabitFlow の教訓から）

<br>

1. **トランザクションの中は DB 操作だけ。** ffmpeg・Groq / Gemini API の呼び出し・ジョブのエンキュー・broadcast は外で行う<br>
2. **ジョブの引数は ID だけ。** `perform` の中で `find` し、`ApplicationJob` に `discard_on ActiveRecord::RecordNotFound` を置く<br>
3. **一覧ページを作ったら、その日のうちに Bullet で N+1 を確認する**<br>
4. **本番デプロイの翌日に Render のログを確認する**（#50 で Sentry を入れたあとは Sentry も）<br>
5. **利用者の文章（文字起こし・タイトル・プロンプト）をログに出さない。** `filter_parameters` は完全一致の正規表現で書く<br>
6. コマンドは必ず `docker compose exec web bin/rails ...`。ブランチは削除せず前進コミットのみ<br>
7. **外部 AI のモデルは月に1回確かめる。** Groq のモデル一覧と Google の非推奨の一覧（https://ai.google.dev/gemini-api/docs/deprecations）を見る。モデルは廃止の日より前に、エラーなしで別のモデルへ自動転送されることがある（HabitFlow technical-notes 237）<br>
8. **API キー・トークン・パスワードは環境変数だけに置く。** コード・チャット・Issue・スクリーンショットに貼らない<br>
9. **コミットメッセージの先頭に種類を付ける。** `feat:`（機能）/ `fix:`（不具合）/ `docs:` / `test:` / `refactor:` / `chore:`（設定・依存）<br>
10. **PR の本文は「背景・変更点・確認したこと・`Closes #番号`」の4つ。** `.github/pull_request_template.md`（#1）を使い、ISSUE と紐づける<br>
11. **Week 4 から、週の終わりに GitHub Releases でリリースノートを書く。** v0.1.0（Week 4）・v0.2.0（Week 5）・v0.3.0（Week 6）・v0.4.0（Week 7）・v1.0.0（#62）。「何を作ったか・何を直したか・なぜそうしたか」を書く<br>
12. **使ってみて気づいたことは `feedback` ラベルの Issue に残す。** 直すなら対応する ISSUE で `Closes`、直さないと決めたら理由を書いて閉じる（やらない判断も記録として残す）

<br>

---

<br>

## Week 1: 環境構築・認証・デプロイ（20SP）

<br>

### Issue #1: Docker + Rails 8.1 環境構築 + Tailwind CSS + ffmpeg + CI
**ストーリーポイント: 4**　**Dependencies: なし**

**説明:**<br>
Ruby 3.4.13 / Rails 8.1.4.1 / PostgreSQL 16 / Tailwind CSS v4 の開発環境を Docker で作る。音声処理に使う ffmpeg もイメージに入れる。

**タスク:**
- [ ] `Dockerfile.dev`（`apt-get install ffmpeg` を含む）・`docker-compose.yml`・`bin/docker-entrypoint`（server.pid 削除）を作成
- [ ] `rails new . --database=postgresql --css=tailwind --skip-solid --skip-kamal --skip-active-storage --skip-action-text --skip-action-mailbox --skip-action-mailer --skip-jbuilder`（使わない機能は入れない。solid_cable は #23・GoodJob は #10 で入れる）
- [ ] コンテナの中（`/app`）で実行するとアプリ名が `App` になるため、`module Koelog`・DB 名（`koelog_*`）・画面のタイトルを直す
- [ ] `rails-i18n` を入れる（`default_locale = :ja` でエラーメッセージを日本語にするため）
- [ ] `config/application.rb` に `config.time_zone = "Tokyo"` と `config.i18n.default_locale = :ja` を最初に設定
- [ ] `.env.example` を作成し（変数名だけを書き、値は書かない）、`.gitignore` で除外されていないことを確認
- [ ] 最初のコミットの前に `git check-ignore -v .env config/master.key` で、両方が除外されていることを確認（公開リポジトリのため）
- [ ] `Procfile.dev` の Tailwind は `bin/rails tailwindcss:watch[always]` にする（TTY のない Docker では watch が止まり、foreman が web ごと止めるため。HabitFlow technical-notes 236）
- [ ] `rails new` が作る `.github/workflows/ci.yml`（test / lint / scan_js / scan_ruby）が動くことを確認し、以降は4つとも成功してから main にマージする
- [ ] `.github/dependabot.yml`（bundler・docker・github-actions を週1回。マイナー・パッチはグループにまとめる）
- [ ] `.rubocop.yml`：`rubocop-rails-omakase` をもとに、変えたルールの上に「なぜ変えたか」をコメントで書く（変えないならそのまま使うと書く）。`bin/rubocop` が 0 offenses
- [ ] `.github/pull_request_template.md`（背景・変更点・確認したこと・`Closes #番号`）
- [ ] GitHub の Settings → Rules → Rulesets で main を保護（削除禁止・force push 禁止・test / lint / scan_js / scan_ruby の成功が必須。自分は Bypass list に入れる）
- [ ] README に起動手順を記載

**完了条件:**
- `docker compose up` でウェルカムページが表示される
- `docker compose exec web ffmpeg -version` と `ffprobe -version` が動く
- `docker compose exec web bin/rails runner 'p Time.zone.name'` が `"Tokyo"` を返す
- GitHub Actions の4つのジョブが成功する
- `.env` と `config/master.key` がコミットされていない

---

### Issue #2: データベース設計の確定
**ストーリーポイント: 1**　**Dependencies: #1**

**説明:** `docs/er_diagram.md` の5テーブル（users / user_identities / recordings / transcription_chunks / prompt_templates）を確定する。あとから列を足すマイグレーションを減らすため、話者識別・検索に使う列も最初から作る。

**タスク:**
- [ ] ER図（Mermaid）・テーブル定義書の最終確認
- [ ] 予約語チェック：5テーブルの全列と enum の全部の値を、`ActiveRecord::Base.dangerous_attribute_method?`（列名・`値?`・`値!`）と `dangerous_class_method?`（enum のスコープ）で調べる。`save` が true になることも確かめ、チェック自体が働いていることを確認する（7列だけを見る1行のコマンドでは、name・email・title や enum の値を調べられないため）
- [ ] インデックス設計の確認（`pg_trgm` を Neon で有効にできることを、Neon 公式の「Postgres extensions」の一覧で確認する。PostgreSQL 16 で 1.6。実際に有効にできるかは #4 で確かめる）

**完了条件:** 全テーブル・制約・インデックスが設計書に記載され、予約語が使われていないこと

---

### Issue #3: 共通レイアウト（ヘッダー・メニュー・トースト）
**ストーリーポイント: 2**　**Dependencies: #2**

**タスク:**
- [ ] `application.html.erb` にヘッダー（ロゴ・録音一覧・アップロード・設定・ログアウト）。項目は `ApplicationHelper#header_nav_items` にまとめ、PC とスマホで共通にする
- [ ] まだ画面がない項目は押せない表示（`aria-disabled="true"`）にする。画面を作る ISSUE でリンクに変える（録音一覧 #13・アップロード #14・設定 #34・ログアウト #7）
- [ ] 768px 未満はハンバーガーメニュー（Stimulus の `menu_controller.js`。✕・背景・Esc で閉じ、`aria-expanded` を切り替える）
- [ ] フラッシュをトーストで表示（`aria-live="polite"`。notice は4秒で消え、alert は閉じるまで残す）
- [ ] 色と文字はモックアップに合わせ、Tailwind の `@theme` に登録する
- [ ] `root` は仮のトップページ（`HomeController#index`）にする。ログイン（#7）も録音一覧（#13）もまだないため、振り分けは #7・#13 で入れる
- [ ] `rails new` が作った使わないファイル（`hello_controller.js`・PWA のファイル）を削除し、アイコンを KoeLog のロゴにする

**完了条件:** PC とスマホでヘッダーが崩れず、メニューを開閉でき、フラッシュがトーストで表示されること

---

### Issue #4: Render + Neon への初回デプロイ
**ストーリーポイント: 3**　**Dependencies: #3**

**タスク:**
- [ ] Neon で KoeLog 用のプロジェクトを作成（**Render と同じリージョン**・Compute は 0.25 CU 固定）
- [ ] 本番用 `Dockerfile` に ffmpeg を追加
- [ ] Thruster を外し、Puma を直接起動する（`CMD ["./bin/rails", "server"]`・`EXPOSE 10000`。Gemfile の thruster と `bin/thrust` も削除）。Thruster は 80 番で待ち受けて Render の PORT（10000）と合わず、読み込みのタイムアウト（既定30秒）では 600MB のアップロード（#14）が終わらないため。HTTPS と HTTP/2 は Render の入口が受け持つ
- [ ] `bin/docker-entrypoint` は `db:prepare` ではなく `db:migrate`（Neon は CREATE DATABASE 権限がない）・Puma は `exec` で起動
- [ ] `config/database.yml` の production は `url: <%= ENV["DATABASE_URL"] %>` だけで接続先を決める（`ENV.fetch` にしない。Docker のビルド中の `assets:precompile` には `DATABASE_URL` がないため）
- [ ] `config/environments/production.rb`：`config.hosts` に Render が自動で入れる `RENDER_EXTERNAL_HOSTNAME` を許可し、`/up` は Host の確認から外す（`assume_ssl` / `force_ssl` は rails new のまま）
- [ ] Render Web サービス（Docker・Oregon）作成・`RAILS_MASTER_KEY` / `DATABASE_URL` / `WEB_CONCURRENCY=2` を設定（2025年12月8日以降に作ったサービスは Render が `WEB_CONCURRENCY` を自動で入れ、Puma はその数で Worker を作るため、#10 の前提の 2 を明示する）
- [ ] `DATABASE_URL` は Neon の **直接の接続**（ホスト名に `-pooler` を付けない）。プール接続ではマイグレーションと GoodJob のアドバイザリーロックが失敗する（HabitFlow technical-notes 233）
- [ ] 本番 URL で仮のトップページ（#3）と CSS が表示され、Render の Logs に `Workers: 2` が出ることを確認
- [ ] Neon の SQL Editor で `SELECT name, default_version FROM pg_available_extensions WHERE name = 'pg_trgm';` を実行し、1.6 が返ることを確認（拡張そのものは #11 のマイグレーションで入れる。ここでは入れない）

**完了条件:** 本番でページと CSS が表示され、再デプロイしてもエラーなく起動すること

---

### Issue #5: User / UserIdentity モデルの作成
**ストーリーポイント: 2**　**Dependencies: #4**

**タスク:**
- [ ] マイグレーション（name / email / password_digest）。email は NOT NULL・`UNIQUE(email)`、password_digest は NULL 可（Google で作ったアカウントにはパスワードがない）
- [ ] `has_secure_password validations: false, reset_token: false`（パスワード再設定は作らないので、再設定のトークンも付けない）・`normalizes :email, with: ->(email) { email.strip.downcase }`（保存するときと `find_by(email:)` で探すときの両方で小文字にする）・email は常に必須。password は /signup（`context: :signup`）とパスワードの変更・設定（`context: :password_change`、#34）だけ必須。入れたときだけ 8文字以上・72バイト以内（bcrypt の上限。`validations: false` では Rails の検証も止まるため自分で書く）・確認用と一致
- [ ] `AllowedEmail.allowed?(email)`（`ENV.fetch("ALLOWED_EMAILS", "")` を小文字にして比較。空なら誰も登録できない）と、User の「`ALLOWED_EMAILS` に入っていること」の検証（作るときとメールを変えるときだけ。#6・#32・#34 のどの道でも、同じ1か所で止める）
- [ ] `user_identities` テーブルと `UserIdentity` モデル（`UNIQUE(provider, uid)`・`UNIQUE(user_id, provider)`・`t.references :user, index: false`）
- [ ] `User#login_methods_count`（パスワードの有無＋連携の数。#34 で「最後のログイン手段は解除させない」に使う）
- [ ] フィクスチャの確認・モデルテスト

**完了条件:** パスワードがハッシュ化されて保存され、モデルテストが通ること

---

### Issue #6: アカウント作成（許可したメールアドレスだけ）
**ストーリーポイント: 2**　**Dependencies: #5**

**説明:** 自分用のアプリなので、環境変数 `ALLOWED_EMAILS`（カンマ区切り）に書いたメールアドレスだけがアカウントを作れるようにする。Groq の無料枠はアプリ全体で共有のため、他の人に使われないようにする意味もある。

**タスク:**
- [ ] 許可リストの確認は、#5 で作った User の検証（`AllowedEmail.allowed?`）を使う。保存は `user.save(context: :signup)`（パスワードを必須にするため）
- [ ] `UsersController#new / #create`（`/signup`）。許可されていないメールは「このメールアドレスでは登録できません」（許可リストの中身は画面に出さない）
- [ ] 登録成功時の自動ログイン（`reset_session` してから `session[:user_id]`）
- [ ] 初期の議事録プロンプト3つ（会議用・講義用・1on1 用）を作る処理は #35 で追加する

**完了条件:** 許可したメールでだけアカウントを作れ、作成後に仮のトップページ（#3 の root）へ遷移すること

---

### Issue #7: ログイン・ログアウト機能
**ストーリーポイント: 3**　**Dependencies: #6**

**タスク:**
- [ ] `SessionsController`（`/login`・`DELETE /logout`）
- [ ] `current_user` / `logged_in?` / `require_login`（`redirect_to` パラメータつき）
- [ ] `safe_redirect_path?`（`blank?`・文字列でない / `//` 始まり / `\`（ブラウザは `/\` を `//` と同じに扱う）と制御文字 / `URI.parse` で scheme・host がない / `start_with?("/")`）
- [ ] ログイン失敗は「メールアドレスまたはパスワードが違います」（どちらが違うかは言わない）・422
- [ ] ログイン済みでログイン・アカウント作成を開いたら root へ（#13 で録音一覧に変える）
- [ ] `root`（`HomeController#index`）の振り分け：未ログインならログイン画面へ、ログイン済みなら仮のトップページを表示（#13 で録音一覧へのリダイレクトに変える）
- [ ] ヘッダー：未ログインのときはロゴだけにする（`logged_in?`）。「ログアウト」を `button_to`（`DELETE /logout`）にする（`header_nav_items`）
- [ ] ログイン画面に「アカウントを作成」（/signup）、アカウント作成画面（#6）に「ログインはこちら」（/login）のリンクを置く（#6 の時点では /login がないため置いていない）

**完了条件:** ログイン・ログアウトが動き、未ログイン時はログイン後に元のページへ戻ること

---

### Issue #8: 認証機能の本番確認
**ストーリーポイント: 1**　**Dependencies: #7**

**タスク:**
- [ ] Render に `ALLOWED_EMAILS` を設定
- [ ] 本番で、許可したメールでの作成・許可していないメールでの拒否・ログイン・ログアウト・ログイン失敗を確認

**完了条件:** 上記がすべて期待どおり動くこと

---

### Issue #9: 認証機能のテスト
**ストーリーポイント: 2**　**Dependencies: #8**

**タスク:**
- [ ] SimpleCov を導入（`test/test_helper.rb` の先頭で開始・並列テストでも結果をまとめる・`coverage/` を `.gitignore` に追加）
- [ ] モデルテスト・アカウント作成（許可 / 不許可 / `ALLOWED_EMAILS` が空）・ログイン / ログアウトの統合テスト・オープンリダイレクト防止のテスト

**完了条件:** `bin/rails test` が 0 failures / 0 errors で、`coverage/index.html` でカバレッジを確認できること

<br>

---

<br>

## Week 2: アップロード・音声の分割（20SP）

<br>

### Issue #10: GoodJob 導入・非同期処理基盤
**ストーリーポイント: 2**　**Dependencies: #9**

**タスク:**
- [ ] GoodJob 4.x 導入・`good_job:install`
- [ ] `execution_mode` は `config/environments/development.rb` と `production.rb` に分けて `:async` を設定
- [ ] スレッド数は `config/initializers/good_job.rb` の `config.good_job.threads`（`GOOD_JOB_THREADS`、既定 2）で決める。`max_threads` は非推奨のため使わない（technical-notes 234）
- [ ] `config/database.yml` の `max_connections`（Rails 8.1 で `pool` から改名）を「Puma のスレッド＋1＋2＋GoodJob のスレッド」で計算する
- [ ] `config/puma.rb` に `before_fork` / `before_worker_boot` / `before_worker_shutdown` / `at_exit` の GoodJob の停止・再起動を書く（Puma の cluster mode で GoodJob の async を使うため。technical-notes 235）
- [ ] `enable_listen_notify = false`（Neon の Compute を止めやすくするため。HabitFlow と同じ設定）
- [ ] `poll_interval = 10`（LISTEN/NOTIFY の代わりに10秒ごとに探す。開発の既定は -1〔探さない〕のため、必ず書く）・`dequeue_query_sort = :scheduled_at`（書かないと非推奨の警告が出る）
- [ ] 動作確認用の `PingJob`（pid をログに出すだけ）を作る。本番では Neon の SQL Editor から `good_jobs` に入れて確かめる（Render の無料プランではシェルを使えないため）
- [ ] 手元でも `WEB_CONCURRENCY=2` で起動し、2つの Worker の中で GoodJob が動くことを確認
- [ ] `ApplicationJob` に `discard_on ActiveRecord::RecordNotFound`

**完了条件:** テスト用ジョブが開発環境・本番環境で実行されること

---

### Issue #11: Recording モデルの作成
**ストーリーポイント: 2**　**Dependencies: #10**

**タスク:**
- [ ] マイグレーション（設計書どおり。`transcription_mode`・`speaker_names` もここで作る。`t.references :user, index: false`）
- [ ] `enum :status, { uploaded: 0, splitting: 1, transcribing: 2, completed: 3, failed: 4 }`・`enum :transcription_mode, { standard: 0, speaker: 1 }`（Rails 8 のキーワード形式に注意）
- [ ] バリデーション（title 必須・100文字以内）・`progress_percentage`・`error_message`（error_code → 日本語）
- [ ] `tmp_audio_dir`（`config.x.tmp_audio_root` の下の id のフォルダ。開発・本番は `tmp/recordings`、テストは `tmp/recordings_test/プロセスの番号`。保存前は例外にする）と `purge_tmp_audio!`（フォルダがなくても落ちない。録音の削除が確定したあとにも呼ぶ）
- [ ] `User` に `has_many :recordings, dependent: :destroy`（ユーザーの削除で、録音と一時音声も消す）
- [ ] `pg_trgm` を有効にするマイグレーションと、検索用の GIN インデックス（#49 で使う。`pg_trgm` を先に流す）

**完了条件:** モデルテストが通ること

---

### Issue #12: TranscriptionChunk モデルの作成
**ストーリーポイント: 2**　**Dependencies: #11**

**タスク:**
- [ ] マイグレーション（`segments jsonb default: [], null: false`・`engine`・`UNIQUE(recording_id, position)`・`index: false` で重複インデックス防止）
- [ ] インデックスは `(engine, transcribed_at)`（Groq の利用量の集計用）
- [ ] `enum :status`・`enum :engine, { groq: 0, gemini: 1 }`・`scope :transcribed_since, ->(time) { where(transcribed_at: time..) }`
- [ ] `TranscriptionChunk.groq_usage_seconds_since(time)`（`groq.transcribed_since(time).sum(:duration_seconds)`）
- [ ] 検証：`position` は0以上の整数・`start_seconds` は0以上・`duration_seconds` は0より大きい。`(recording_id, position)` の重複は DB の UNIQUE だけで止める
- [ ] `Recording` に `has_many :transcription_chunks, -> { order(:position) }, dependent: :delete_all`（クラスができる前に書くと録音の削除が落ちるため、#11 では書かない）

**完了条件:** モデルテストが通り、利用量の集計が1クエリで返ること

---

### Issue #13: 録音一覧ページ
**ストーリーポイント: 2**　**Dependencies: #12**

**タスク:**
- [ ] `RecordingsController#index`（`current_user.recordings.for_list`。新しい順・長い `transcript_text` は読み込まない）
- [ ] 状態バッジ・録音の長さ・録音日・失敗の理由・話者識別の印の表示・Empty State（`RecordingsHelper`。アップロードのボタンは #14 まで押せない表示）
- [ ] ログイン後・アカウント作成後・ログイン済みでログイン画面を開いたときのリダイレクト先と、`root` の振り分け先（ログイン済み）を録音一覧にする。仮のトップページのビュー（`app/views/home/index.html.erb`）は削除する
- [ ] ヘッダーの「録音一覧」をリンクにする（`header_nav_items` の path に `recordings_path`）
- [ ] Bullet を入れて N+1 を確認（開発は画面の左下とコンソールに出す・テストは例外にする）。録音が2件でも10件でもクエリの数が同じこともテストで確かめる

**完了条件:** 自分の録音だけが新しい順に表示されること

---

### Issue #14: アップロード機能
**ストーリーポイント: 4**　**Dependencies: #13**

**説明:**<br>
音声は 8MB ずつ分けて送り、送り終えてから録音を作る。1回で送ると、Puma と Rack が同じ内容を1つずつ一時保存し、ディスクを2倍（600MB の録音で約1.2GB）使うため。分けて送れば、途中で切れても続きから送れる。PR は2つに分ける（① 受け取り・画面・詳細ページ ② 終わるまでの目安）。

**タスク:**
- [ ] `RecordingsController#new / #create`（送り終えた音声から録音を作る。タイトルのエラーでは、音声を送り直さずに済むようにする）
- [ ] `AudioUploadsController#create / #update` と `AudioUpload`：音声を 8MB ずつ受け取り、`tmp/uploads/` のファイルに足していく。位置がずれたら 409 で受け取り済みの大きさを返す。1時間より前に止まったものは、次のアップロードのときに消す
- [ ] 送り終えた音声を `tmp/recordings/{id}/original.{ext}` に移動する（DB には保存しない。コピーではなく移動なので、ディスクを二重に使わない）
- [ ] `config/puma.rb` の `http_content_length_limit` を 10MB にする（大きすぎる送信を、受け取る前に 413 で断る）
- [ ] `RecordingsController#show`：詳細ページの最小の形（タイトル・状態・録音日・長さ・元ファイル名・一覧に戻る）。送信に成功したらここへ移る。進捗の自動更新は #23・完了の表示は #24 で足す
- [ ] ヘッダーの「アップロード」をリンクにする（`header_nav_items` の path に `new_recording_path`）。録音一覧（#13）の「＋ アップロード」「最初の録音をアップロード」もリンクにする
- [ ] 録音一覧（#13）のカードを、詳細ページへのリンクにする
- [ ] 形式チェック（拡張子は送る前に、`Marcel` による中身の判定は最初の 8MB が届いたときに行う）・サイズ上限 600MB（VP-20 標準の MP3 128kbps で約10時間分）。`Marcel` は Gemfile に書く（Active Storage を読み込んでいないため）
- [ ] Stimulus でファイル選択時の事前チェック・送信中の進捗（%）表示・二重送信防止・通信が切れたときの送り直し（Turbo の送信では進捗が取れないので XMLHttpRequest を使う）
- [ ] `filter_parameters` にタイトルとファイル名を足す（#31 を待つと、それまで本番のログに出るため）
- [ ] `test/fixtures/files/` に1秒の音声（`short.mp3`・`short.wav`）を置く
- [ ] タイトル未入力時はファイル名（拡張子なし）を入れる
- [ ] 終わるまでの目安を表示（1時間以上かかるときだけ。送信は止めない）。録音の長さはブラウザの `audio` 要素で読み、読めなければファイルのサイズから概算する。10分ごとのチャンクの数を n として（最後の残りが1秒未満なら数えない。#16 の AudioSplitter とそろえる）、待ち時間は「(n - 1) ÷ 24 の商 × 24時間 ＋ 余り ÷ 6 の商 × 1時間」（1時間に6個・1日に24個まで送れるため）

**完了条件:** MP3 / WAV はアップロードでき、詳細ページに移ること。それ以外の形式・600MB 超は日本語のエラーになること

---

### Issue #15: 録音の長さの取得
**ストーリーポイント: 1**　**Dependencies: #14**

**タスク:**
- [ ] `AudioProbe.duration`：`ffprobe` で長さを調べる。コマンドは配列で渡し、`-f mp3` / `-f wav` を付けて、中身が別の形式のファイルを読ませない
- [ ] 録音を作るリクエストの中で、音声を移したあと（トランザクションの外）に調べ、`duration_seconds` に保存する。ジョブにしないのは、10時間の MP3 でも1秒かからず、画面の自動更新（#23）より前でも結果がすぐ見えるため。音声の保存は #14、ジョブのエンキューは #19 で行う
- [ ] 壊れたファイルは、録音を残して `failed` / `invalid_audio` にし、音声はすぐ消す。`ffprobe` は壊れていても終了コード 0 で `N/A` を返すことがあるので、0 より大きい数字が取れたかで判断する。「アップロードしました」は出さない
- [ ] 30秒で終わらなければ `timeout` コマンドで打ち切り、壊れたファイルと同じ失敗にする（Ruby の `Timeout` は、`ffprobe` が終わるまで待ってしまうため）。ログには終了コードだけを残す
- [ ] `ffprobe` が入っていないときは、ファイルのせいにせず例外にする（録音も残さない）
- [ ] 長さの情報がない可変ビットレートの MP3 は、長さがずれることがある。対応せず、README に注意を書く（VP-20 の MP3 は固定ビットレートなのでずれない）

**完了条件:** アップロード後に長さが保存され、壊れたファイルは失敗になること

---

### Issue #16: 音声の変換・分割サービス（AudioSplitter）
**ストーリーポイント: 4**　**Dependencies: #15**

**タスク:**
- [ ] `AudioSplitter.create_chunks!(recording)`（`app/models/audio_splitter.rb`）：録音の長さから、チャンク（`start_seconds` / `duration_seconds`）を DB に作る。長さは通常モード 600秒・話者識別モード 1,800秒（#40 で使う）。この時点ではファイルを作らない
  - 最後の残りが1秒未満なら、前のチャンクに足す（25分の録音でも、ffprobe では 1500.03秒と出るため）
  - 録音の行をロックし、チャンクがもうあれば何も作らずにそれを返す（ジョブがやり直されても、二重に作らないため）
- [ ] `AudioSplitter.extract(chunk) { |path| … }`：チャンクのジョブが送る直前に、元ファイルから `-ss` / `-t` でその長さだけ切り出す。ブロックが終わったら、例外のときも必ず削除する（サーバーの一時フォルダに置くのは「元ファイル＋1チャンク」だけにするため）
  - 通常モードの MP3：再エンコードせずに切り出す（`-c copy`）。128kbps でも10分で約9.6MB のため 25MB に収まり、CPU をほとんど使わない（Render 無料プランは CPU が少ないため）
  - 通常モードの WAV（リニアPCM）：16kHz・モノラル・32kbps の MP3 に変換しながら切り出す
  - 話者識別モード：形式にかかわらず 16kHz・モノラル・32kbps の MP3 に変換する（30分で約7.2MB）
- [ ] コマンドは配列で渡す（`Open3.capture3(*args)`、シェル経由にしない）・`timeout` コマンドで300秒で打ち切る（本番は CPU が 0.1 のため長めにする）
- [ ] 録音の終わりより後ろを切り出しても、ffmpeg は終了コード 0 で読めないファイルを作る。終了コードだけでなく、`AudioProbe` で長さが取れるかも見る
- [ ] 失敗は2種類の例外に分ける：元の音声がない `SourceMissing` と、切り出せない `ExtractFailed`（録音を失敗にするのは #20）
- [ ] 録音に付いた曲名などの情報は、切り出したファイルに入れない（Groq に送るのは音声だけにするため）
- [ ] 待ち時間の目安（#14 の `upload_controller.js`）のチャンクの数え方をそろえる
- [ ] VP-20 の4形式（MP3 128 / 32 / 8kbps・PCM）と同じ設定の音声を、テストの中で作って確認する（大きい音声をコミットしないため）

**完了条件:** 25分の録音が通常モードで3チャンク（10分・10分・5分）になり、切り出した各ファイルが 25MB 未満で、送信後に残っていないこと

---

### Issue #17: アップロード・分割のテスト
**ストーリーポイント: 3**　**Dependencies: #16**

**タスク:**
- [ ] 形式・サイズ・他人の録音へのアクセス（404）は #14、壊れた音声は #15、分割数と切り出しは #16 でテストした。重ねて書かず、抜けがないかを見直す
- [ ] アップロード → 録音の作成 → チャンクの作成 → 切り出しを、MP3 と WAV で続けて通すテスト
- [ ] VP-20 の実際の録音を手元で分割し、切り出した音声を聞いて、開始位置と境目を確かめる（録音はコミットしない）

**完了条件:** テストが通ること

<br>

---

<br>

## Week 3: 文字起こし・進捗表示（20SP）

<br>

### Issue #18: Groq Whisper API クライアント
**ストーリーポイント: 4**　**Dependencies: #17**

**タスク:**
- [ ] `GroqTranscriptionClient`（faraday + multipart・`language: "ja"`・`response_format: "verbose_json"`）
- [ ] 戻り値は `{ text:, segments:, model: }` の Hash
- [ ] エラーを種類ごとの例外に分ける（429 は待つ秒数を持つ `RateLimited`。`retry-after` がなければ60秒・5xx / 422 / 498 / 時間切れ / 切断は `Retryable`・そのほかの 4xx は `Fatal`）。422 と 498 は、もう一度送れば通ることがあるため
- [ ] つなぐまで10秒・返事は120秒で打ち切る。ログと例外には、モデル名・状態コード・秒数だけを残す（API のエラー本文は出さない）
- [ ] API キーは、送るときに `ENV.fetch("GROQ_API_KEY")` で読む（キーがなくても、起動と CI が通るように）。Groq のコンソールで Global ZDR を有効にする
- [ ] 使うモデルは `GroqTranscriptionClient.models` で返す。環境変数 `GROQ_MODELS`（カンマ区切り）で変えられ、空なら `whisper-large-v3` と `whisper-large-v3-turbo` を使う。先に書いたモデルから使う（モデルが廃止・自動転送されても Render の環境変数だけで切り替えられる。HabitFlow technical-notes 237）
- [ ] 送るモデルは引数で受け取り、使ったモデル名を `model` で返す（`asr_model` への保存は #20）。Groq の返事にはモデル名が入っていなかったので（2026-12-31 に確認）、送ったモデル名を使う
- [ ] 2つのモデルの無料枠が別々に数えられるかを、実際に送って確かめる。結果（2026-12-31）：v3 に10分の音声を続けて4個送り、2,400秒でも 429 は出なかった。そのあとの turbo も通り、別々かは分からなかった。別々とみなして進め、429 が実際に出たときに見直す（#20）
- [ ] 1つのモデルに、10分のチャンクを1時間に3個送れるかを確かめる。切り出した音声は 600.03秒ほどあり、3個で上限の1,800秒をわずかに超えるため。結果（2026-12-31）：送れたので、1つ分の長さと #14・#22 の計算は変えない
- [ ] 実装前に Groq の Rate Limits ページで上限と最大ファイルサイズを確認し、README の表を更新
- [ ] WebMock を導入し、`WebMock.disable_net_connect!(allow_localhost: true)` でテスト中に本物の API を呼ばないようにする（無料枠を減らさない・API キーなしでも CI が通る）

**完了条件:** WebMock のスタブで正常系・429・5xx・4xx のテストが通ること

---

### Issue #19: 文字起こしの全体ジョブ（TranscribeRecordingJob）
**ストーリーポイント: 3**　**Dependencies: #18**

**タスク:**
- [ ] アップロードのあと（長さを保存したあと）に `TranscribeRecordingJob.perform_later(recording.id)` を呼ぶ（トランザクションの外）。長さが分からず `failed` になった録音（#15）では呼ばない。ジョブを入れられなければ、録音も音声も残さない
- [ ] `splitting` に変更（`processing_started_at` も保存）→ `AudioSplitter.create_chunks!` でチャンクを作成（中でトランザクションを使う）→ `transcribing` に変更
- [ ] `uploaded` と `splitting` のときだけ進める。途中でプロセスが止まると GoodJob が最初からやり直すので、2回動いても、チャンクを二重に作らず、開始日時も変えない
- [ ] 最初のチャンクの `TranscribeChunkJob` を1つだけ入れる（トランザクションの外）。2つ目からは、前のチャンクのジョブが入れる（#19 では全部をまとめて入れ、#20 で変えた）。`TranscribeChunkJob` は、ここではチャンクを探すだけの空の形にする（中身は #20）
- [ ] 失敗時は `Recording#mark_as_failed!`（`failed` + `error_code` を保存し、一時音声を削除）。一時音声がなければ `interrupted`、想定外の例外は `unknown` にして、例外をもう一度出す（GoodJob は、例外で終わったジョブをやり直さない）
- [ ] 詳細ページの「まだ準備中です」（#14）を、待機中・変換中・文字起こし中（n / m）の表示と進捗バーに変える。自動の更新は #23 で作るので、それまでは読み込み直すように案内する
- [ ] #21 が終わるまで、本番ではアップロードしない（全部のチャンクが終わっても「文字起こし中 n/n」のまま残り、一時音声も消えないため）
- [ ] 動作確認用の `PingJob` とそのテスト（#10）を削除する

**完了条件:** アップロードからチャンク作成までが自動で進むこと

---

### Issue #20: チャンクの文字起こしジョブ（TranscribeChunkJob）
**ストーリーポイント: 4**　**Dependencies: #19**

**タスク:**
- [ ] チャンクが終わったら、次のチャンクのジョブを1つ入れる。順番どおりに進み、429 で待つのも1つだけになる
- [ ] 録音が `transcribing` でなければ、次も入れずに終わる（失敗の理由を書き換えないため）。チャンクがもう `completed` なら、送らずに次を入れる（保存のあと、次を入れる前に止まっても、やり直しで続くように）
- [ ] `AudioSplitter.extract` で切り出した音声を API に送り、`text` / `segments`（録音全体の秒数に変換）/ `asr_model` / `engine` / `transcribed_at` を保存
- [ ] 切り出しの失敗は録音全体を `failed` にし、一時音声を消す（#19 の `Recording#mark_as_failed!`）。`SourceMissing` は `interrupted`、`ExtractFailed` は `ffmpeg_failed`
- [ ] 結果の保存と `completed_chunks_count` の加算を、1つのトランザクションにする（間で止まって数が合わなくならないように）。行をロックし、もう `completed` なら何もしない。加算は `Recording.update_counters(id, completed_chunks_count: 1, touch: true)` で行う
- [ ] 録音の `updated_at` を、送る前と保存のときに変える（#30 が、進んでいる録音ややり直している録音を、止まったとみなさないように）
- [ ] 429 はもう片方のモデルに送る。どちらも 429 なら、短いほうの `retry-after` 秒後に再実行（`resume_at` を保存）・`Retryable`（5xx・422・498・時間切れ・切断）は5回まで送り（間隔は 3・18・83・258秒ほど）、駄目なら `api_error`・`Fatal`（そのほかの 4xx）はすぐに `api_error`・想定外の例外は `unknown` にして、例外をもう一度出す。429 の回数に上限は付けない
- [ ] 失敗のときは、チャンクにも `failed` と `error_code` を保存する。`attempts` は、API に送った回数（429 も含む）を数える
- [ ] Render の環境変数に、本番用の `GROQ_API_KEY` を入れる（開発とは別のキーにする）
- [ ] 録音とチャンクの番号をログに残す（`GroqTranscriptionClient` のログには、モデル名・状態コード・秒数しか出ないため）
- [ ] 429 が出たら、モデル名と待つ秒数をログに残す。#18 では本物の 429 を見られなかったので、はじめて出たときに、`retry-after` が付いているかと、もう片方のモデルに送れるかを確かめる。2つの枠が共有だったら、`GROQ_MODELS` を `whisper-large-v3` だけにし、README の時間と #14・#22 の計算を半分の量に直す
- [ ] 別の録音と重なっても同時に送らないよう、ジョブの同時実行数を1に制限（GoodJob の `good_job_concurrency_rule`。順番待ちの間隔は10秒に固定する）。テスト用のアダプターでは働かないので、開発環境で確かめる
- [ ] 呼び出すクライアントは `chunk.engine` で選ぶ（`TranscriptionChunk#client`。#40 で Gemini を足す）
- [ ] 本物の Groq に、合成した音声（10分20秒）を1つ送って確かめる。結果（2027-01-02）：2チャンクとも1回ずつの送信で終わり、2つ目の時刻は録音全体の600秒から始まった。429 は出なかったので、本物の 429 はまだ見ていない

**完了条件:** 全チャンクが文字起こしされ、429 のときはもう片方のモデルに送り、どちらも使えなければ待ってから再開すること

---

### Issue #21: 完了処理（全文の結合・一時音声の削除）
**ストーリーポイント: 2**　**Dependencies: #20**

**タスク:**
- [ ] 最後のチャンクが終わったら `position` 順に結合して `transcript_text` を作り `completed` に変更
- [ ] 一時音声を削除し `audio_purged_at` を記録
- [ ] 二重に完了処理が走らないよう、行ロック（`with_lock`）で判定
- [ ] 全文を作る処理は `TranscriptBuilder` にまとめる（#40 で話者名つきの全文、#43 で話者名の変更後の作り直しに使う）

**完了条件:** 完了後に全文が保存され、`tmp/recordings/{id}` が残っていないこと

---

### Issue #22: API 利用量の表示・上限ガード
**ストーリーポイント: 3**　**Dependencies: #21**

**タスク:**
- [ ] 直近1時間・24時間の Groq の利用秒数を一覧に表示（2つのモデルの合計。上限は60分・4時間）
- [ ] `TranscriptionChunk.groq_usage_seconds_since` にモデルの指定を足し、モデルごとに数える（#12 では全モデルの合計）
- [ ] Groq のチャンクを送る前に、`GroqTranscriptionClient.models` の順に上限（定数で管理。1モデルにつき1時間1,800秒・24時間7,200秒。ちょうどまでは送る）を超えないモデルを探して送る。#18 では超えても送れたが、それには頼らない。どちらも超える場合は、先に空くほうの時刻まで `wait_until` で後回し（`resume_at` を保存）
- [ ] 上限の値は `config/x` に定数でまとめ、README の表と一致させる

**完了条件:** 上限を超える長さの録音でも、エラーにならず時間をおいて最後まで処理されること

---

### Issue #23: 進捗のリアルタイム表示（Turbo Streams）
**ストーリーポイント: 4**　**Dependencies: #22**

**タスク:**
- [ ] solid_cable を導入（開発・本番とも。本番は Puma のワーカーが2つあるため async では届かない）
- [ ] 詳細ページの進捗部分をパーシャル化し、`id="recording_status_#{id}"` を付ける
- [ ] `turbo_stream_from recording` をビューに置き、ジョブから `broadcast_replace_to recording`（チャンネル名を完全に一致させる）
- [ ] 詳細ページに、4つの段階（✓ アップロード → ✓ 変換 → 文字起こし → 完了）を出す（モックアップの 05-A）
- [ ] #19 で書いた「ページを読み込み直すと、進み具合が分かります」を、「終わるまで、このページを開いたままにしてください」に変える
- [ ] 一覧ページの状態バッジも更新
- [ ] 無料枠待ち（`resume_at` あり）のときは「HH:MM ごろに再開します」を表示
- [ ] 処理中の詳細ページは5分おきに軽い状態確認のリクエストを送る（Render 無料プランは15分アクセスがないとスリープし、待機中のジョブも止まるため）。処理が終わったら止める

**完了条件:** 詳細ページを開いたまま、進捗と完了表示が自動で切り替わること

<br>

---

<br>

## Week 4: 結果の表示・出力（20SP）

<br>

> この週の終わりで「アップロード → 文字起こし → コピー → Claude で議事録」が一通り動く。ここから自分の会議で使い始める。

<br>

### Issue #24: 録音詳細ページ（完了状態）
**ストーリーポイント: 3**　**Dependencies: #23**

**タスク:**
- [ ] 「全文」タブ（`transcript_text`）と「タイムスタンプ付き」タブ（segments から表示）
- [ ] タイトル・録音日・長さ・元ファイル名・文字数の表示
- [ ] 長文でも読みやすい行間・文字サイズ（スマホは 16px 以上）

**完了条件:** 2時間分のテキストでも表示が崩れず、タブを切り替えられること

---

### Issue #25: テキスト編集機能
**ストーリーポイント: 2**　**Dependencies: #24**

**タスク:**
- [ ] `RecordingsController#edit / #update`（完了済みのみ・タイトルと全文・`transcript_edited_at` を更新）
- [ ] 「元の文字起こしに戻す」（`TranscriptBuilder` で作り直す）
- [ ] スマホでは保存・キャンセルをヘッダーに置く（キーボードでボタンが隠れるため）

**完了条件:** 編集内容が保存され、元に戻せること

---

### Issue #26: コピー機能（全文・議事録プロンプト付き）
**ストーリーポイント: 3**　**Dependencies: #25**

**タスク:**
- [ ] Stimulus の `clipboard_controller.js`（`static values` を定義・失敗時はテキストを選択状態にする）
- [ ] 議事録プロンプトは、この時点では `config/locales` の定型文（「誤変換を文脈から補って議事録にしてください」・決定事項・ToDo・論点）。#37 でテンプレートから選べるようにする
- [ ] コピーする中身：プロンプト＋タイトル・録音日・長さ＋全文
- [ ] コピー後にトースト「コピーしました」

**完了条件:** コピーした内容を Claude に貼り付けて議事録が作れること

---

### Issue #27: テキストのダウンロード（.txt / .md）
**ストーリーポイント: 2**　**Dependencies: #26**

**タスク:**
- [ ] `GET /recordings/:id/download?format=txt|md`（`send_data`・UTF-8・ファイル名は「録音日_タイトル.txt」で使えない文字を除く）
- [ ] `.md` は先頭にタイトル・録音日・長さを見出しで入れる
- [ ] 出力の処理は `TranscriptExporter` にまとめる（#46・#47 で形式を足す）
- [ ] リンクに `data-turbo="false"`

**完了条件:** Windows のメモ帳・iPhone の「ファイル」アプリ・Android の「ファイル」アプリで文字化けせずに開けること

---

### Issue #28: 削除機能（M-1 モーダル）
**ストーリーポイント: 2**　**Dependencies: #27**

**タスク:**
- [ ] `RecordingsController#destroy`（物理削除・一時音声も削除）・処理中は削除不可
- [ ] M-1 モーダル（`content_for :modals` での独自モーダル。スマホは下から出るシート）
- [ ] スマホの一覧には削除ボタンを置かない（押し間違い防止。詳細ページから削除）

**完了条件:** 削除後に一覧から消え、DB とファイルの両方に残らないこと

---

### Issue #29: 失敗時の表示と再アップロード導線
**ストーリーポイント: 2**　**Dependencies: #28**

**タスク:**
- [ ] `error_code` ごとの日本語メッセージ（invalid_audio「ファイルを読み込めませんでした」/ ffmpeg_failed「音声の変換に失敗しました」/ api_error「文字起こしサービスでエラーが続きました」/ interrupted「処理が中断されました」/ unknown「予期しないエラーが起きました」）
- [ ] 「もう一度アップロードする」ボタン・「アップロードされた音声は削除済みです」の案内

**完了条件:** どの失敗でも、次にすべきことが画面に書かれていること

---

### Issue #30: 中断された処理の検出
**ストーリーポイント: 3**　**Dependencies: #29**

**説明:** Render の再起動で一時音声が消えた場合、処理が「処理中」のまま止まる。cron に頼らず、画面を開いたときに検出する。

**タスク:**
- [ ] `Recording.mark_stalled_as_failed!`（`splitting` / `transcribing` で `updated_at` が30分以上前、かつ `resume_at` が未設定か過去のもの → `failed` / `interrupted`）。#19 のジョブが、`transcribing` に変えたあと、チャンクのジョブを入れる前に止まったものも、ここで失敗になる
- [ ] 一覧・詳細を開いたときに呼ぶ（自分の録音だけを対象）
- [ ] チャンクジョブ側でも、一時音声がなければ `interrupted` で失敗にする（#20 で作った。ここでは、画面から見て確かめる）

**完了条件:** 一時ファイルを手動で消したとき、画面を開くと「処理が中断されました」と表示されること

---

### Issue #31: 個人情報をログに残さない設定
**ストーリーポイント: 3**　**Dependencies: #30**

**タスク:**
- [ ] `filter_parameters` に `/\Atranscript_text\z/`・`/\Aname\z/`・`/\Abody\z/`・`/\Aq\z/`（検索語）などを完全一致で追加（タイトルとファイル名は #14 で追加済み）
- [ ] コード中のログ出力は ID と件数・秒数だけにする（文字起こし結果・API のエラー本文を出さない）
- [ ] Groq へ送るのは音声チャンクだけで、タイトル等を送らないことを確認

**完了条件:** 本番ログで、アップロード・編集・API エラーのどれでも利用者の文章が出ていないこと

<br>

---

<br>

## Week 5: Google・LINE ログイン・設定・議事録プロンプト（20SP）

<br>

### Issue #32: Google ログイン
**ストーリーポイント: 4**　**Dependencies: #31**

**タスク:**
- [ ] `omniauth-google-oauth2`・`omniauth-rails_csrf_protection`（開始は POST のみ・`button_to` に `data: { turbo: false }`）
- [ ] ログイン画面（#7 の `app/views/sessions/new.html.erb`）の上に「Google でログイン」ボタンと「または」の区切りを置く（#7 では、押せないボタンを置かないように外した）
- [ ] Google Cloud の OAuth 同意画面は「テスト」のまま、自分の Google アカウントだけをテストユーザーにする
- [ ] コールバックの判定順：① `(provider, uid)` の連携があればログイン ② ログイン中なら今のアカウントに連携（#34 の設定画面から）③ `email_verified` が true で、`ALLOWED_EMAILS` に入っているメールなら、同じメールのアカウントに連携してログイン（なければ作成）④ それ以外は「このアカウントではログインできません」
- [ ] `GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET` は環境変数。本番と開発でリダイレクト URI を分けて登録

**完了条件:** 自分の Google アカウントでログインでき、許可していない Google アカウントは拒否されること

---

### Issue #33: LINE ログイン
**ストーリーポイント: 4**　**Dependencies: #32**

**タスク:**
- [ ] `omniauth-line-v2_1`（開始は POST のみ）
- [ ] ログイン画面に「LINE でログイン」ボタンを置く（#32 の「Google でログイン」の下）
- [ ] LINE Developers のチャネルは「開発中」のまま（チャネルの管理者だけがログインできる。自分用なので公開しない）
- [ ] **LINE でのログインは、設定画面で連携済みのアカウントだけ。** LINE はメールアドレスを返さないことがあるため、新しいアカウントは作らず、同じメールの既存アカウントにも自動で統合しない（HabitFlow technical-notes 221）
- [ ] 連携していない LINE アカウントでは「設定画面で LINE を連携してから使ってください」
- [ ] `LINE_CHANNEL_ID` / `LINE_CHANNEL_SECRET` は環境変数

**完了条件:** 設定画面で連携したあと、LINE でログインできること

---

### Issue #34: 設定ページ（アカウント・パスワード・連携）
**ストーリーポイント: 4**　**Dependencies: #33**

**タスク:**
- [ ] `/settings`：ユーザー名・メールアドレスの変更（メールは `ALLOWED_EMAILS` に入っているものだけ）
- [ ] パスワードの変更（今のパスワードが必要）。パスワードがないアカウント（Google だけで作った）は「パスワードを設定する」
- [ ] Google・LINE の連携の追加・解除。**最後のログイン手段は解除させない**（`login_methods_count == 1` ならボタンを無効にし、サーバー側でも拒否）
- [ ] 解除の確認は M-4 モーダル
- [ ] 議事録プロンプトの設定（#36）へのリンク
- [ ] ヘッダーの「設定」をリンクにする（`header_nav_items` の path に `settings_path`）

**完了条件:** 連携の追加・解除とパスワード変更ができ、ログインできなくなる操作はできないこと

---

### Issue #35: PromptTemplate モデルと初期テンプレート
**ストーリーポイント: 2**　**Dependencies: #34**

**タスク:**
- [ ] マイグレーション（name / body / position / is_default・`UNIQUE(user_id) WHERE is_default`・`t.references :user, index: false`）
- [ ] バリデーション（name 必須・50文字以内 / body 必須・4,000文字以内）
- [ ] アカウント作成時に初期テンプレート3つ（会議用〔既定〕・講義用・1on1 用）を作る（既存のアカウントには `bin/rails runner` の一度きりの処理で作る）
- [ ] 既定を変えるときは、トランザクションの中で古い既定を外してから付ける

**完了条件:** アカウント作成後に3つのテンプレートがあり、既定は1つだけであること

---

### Issue #36: 議事録プロンプトの管理画面
**ストーリーポイント: 3**　**Dependencies: #35**

**タスク:**
- [ ] `/prompt_templates`（一覧・作成・編集・削除・「既定にする」・上下の並び替え）
- [ ] 本文の入力欄の下に「コピーするときは、この文のあとにタイトル・録音日・全文が続きます」と表示
- [ ] 削除の確認は M-3 モーダル。最後の1つは削除させない・既定を削除したら一番上を既定にする

**完了条件:** テンプレートの作成・編集・削除・既定の変更・並び替えができること

---

### Issue #37: コピー時にテンプレートを選ぶ
**ストーリーポイント: 1**　**Dependencies: #36**

**タスク:**
- [ ] 詳細ページの「議事録プロンプト付きでコピー」は既定のテンプレートを使う。横の ▾ から別のテンプレートを選んでコピーできる

**完了条件:** 選んだテンプレートの文でコピーされること

---

### Issue #38: Week 5 のテスト
**ストーリーポイント: 2**　**Dependencies: #37**

**タスク:**
- [ ] OmniAuth のテストモード（`OmniAuth.config.mock_auth`）で、Google の4つの判定順・LINE の連携あり / なし
- [ ] 最後のログイン手段を解除できないこと・既定のテンプレートが1つだけになること・他人のテンプレートにアクセスできないこと（404）

**完了条件:** テストが通ること

<br>

---

<br>

## Week 6: 話者識別モード（20SP）

<br>

### Issue #39: Gemini 文字起こしクライアント
**ストーリーポイント: 4**　**Dependencies: #38**

**タスク:**
- [ ] 実装前に、Gemini の音声文字起こしと話者識別の公式ドキュメントで、モデル名・1回の長さの上限・送れるファイルの大きさ・無料枠の上限を確認し、README を更新。最後のチャンクは30分を1秒近く超えることがあるので、送れるかも確かめる
- [ ] `GeminiTranscriptionClient`：話者識別ありで文字起こしし、`{ text:, segments: [{ start:, end:, speaker:, text: }], model: }` を返す
- [ ] モデル名は `DEFAULT_GEMINI_MODEL` と `GEMINI_MODEL = ENV.fetch("GEMINI_MODEL", DEFAULT_GEMINI_MODEL)`。`temperature` などは既定値のまま使う（HabitFlow technical-notes 237）
- [ ] API キーは `ENV.fetch("GEMINI_API_KEY")`
- [ ] 例外は Groq と同じ3種類（`RateLimited` / `Retryable` / `Fatal`）に加え、1日の無料枠を使い切ったことが分かる `QuotaExhausted`

**完了条件:** スタブで正常系・429・無料枠切れ・5xx・4xx のテストが通ること

---

### Issue #40: 話者識別モードの処理
**ストーリーポイント: 4**　**Dependencies: #39**

**タスク:**
- [ ] `speaker` モードの録音は 1,800秒（30分）ごとのチャンクにし、`engine: :gemini` で作る
- [ ] segments の `speaker`（例：`spk_1`）を保存
- [ ] `TranscriptBuilder` が、話者が変わるごとに「話者1：…」の行で全文を作る
- [ ] Groq の利用量の計算に Gemini のチャンクが入らないことを確認

**完了条件:** 話者識別モードの録音が、話者ごとの行に分かれた全文で完了すること

---

### Issue #41: Gemini の上限・失敗時に Groq へ切り替える
**ストーリーポイント: 3**　**Dependencies: #40**

**タスク:**
- [ ] 429 は `retry-after` に従って待つ
- [ ] 1日の無料枠を使い切った（`QuotaExhausted`）ときは、残りのチャンクを `engine: :groq` に切り替えて続ける（その部分は話者なし。音声は手元にあるのでやり直しは不要）
- [ ] 切り替えるときは、30分のチャンクを10分ごとに分け直す。30分をわずかに超えるチャンクは、Groq の1時間の上限（1,800秒）に収まらず、ずっと送れないため
- [ ] 詳細ページに「話者識別の無料枠を使い切ったため、00:30:00 以降は話者なしで文字起こししました」を表示

**完了条件:** Gemini が使えなくなっても、録音が失敗せずに最後まで文字起こしされること

---

### Issue #42: アップロード画面の「話者を分ける」
**ストーリーポイント: 1**　**Dependencies: #41**

**タスク:**
- [ ] チェックボックス「話者を分ける（Gemini を使う）」。初期値はオフ
- [ ] チェックしたときは、Groq の待ち時間の目安（#14）を出さない（Gemini の無料枠を使うため）
- [ ] チェックしたときだけ、注意書き「Google の無料枠を使うため、送った音声が Google のサービス改善に使われます。社外秘の会議ではオフにしてください」を表示

**完了条件:** チェックの有無で `transcription_mode` が保存されること

---

### Issue #43: 話者の表示と話者名の変更（M-2）
**ストーリーポイント: 3**　**Dependencies: #42**

**タスク:**
- [ ] 全文・タイムスタンプ付きの両方で、話者ごとに色分けして表示
- [ ] M-2 モーダルで「話者1 → 山田」のように名前を付け替え（`speaker_names` に保存）
- [ ] 全文をまだ編集していなければ `TranscriptBuilder` で作り直す。編集済みなら、行頭の「話者1：」だけを新しい名前に置き換える
- [ ] 「30分の区切りをまたぐと、同じ人が別の話者番号になることがあります」の案内

**完了条件:** 名前を付け替えると、全文・タイムスタンプ付き・コピー・ダウンロードのすべてに反映されること

---

### Issue #44: 話者識別の実機検証
**ストーリーポイント: 3**　**Dependencies: #43**

**タスク:**
- [ ] VP-20 で2人・3人・4人の会話を録り、話者の分かれ方・30分の区切りでの話者番号のずれ・処理時間を記録
- [ ] 結果を `docs/speaker_verification.md` にまとめ、README に「何人までなら実用になるか」を書く

**完了条件:** 話者識別モードを使う場面の目安が、根拠つきで決まっていること

---

### Issue #45: 話者識別のテスト
**ストーリーポイント: 2**　**Dependencies: #44**

**タスク:**
- [ ] 話者識別モードの分割数・全文の作り方・話者名の変更（編集前 / 編集後）・Groq への切り替え・他人の録音の話者名を変えられないこと

**完了条件:** テストが通ること

<br>

---

<br>

## Week 7: 出力形式・検索・品質（20SP）

<br>

### Issue #46: 字幕形式のダウンロード（.srt / .vtt）
**ストーリーポイント: 2**　**Dependencies: #45**

**タスク:**
- [ ] `TranscriptExporter` に srt / vtt を追加（segments から作る。話者があれば「山田：」を先頭に付ける）
- [ ] 時刻の形式（srt は `00:01:02,500`、vtt は `00:01:02.500`）のテスト

**完了条件:** 作ったファイルを VLC などの動画プレーヤーで字幕として読み込めること

---

### Issue #47: Word 形式のダウンロード（.docx）
**ストーリーポイント: 3**　**Dependencies: #46**

**タスク:**
- [ ] `rubyzip` で最小限の .docx（タイトル・録音日・長さの見出し＋本文の段落）を組み立てる。外部のサービスは使わない
- [ ] 話者識別モードでは、話者名を太字にする
- [ ] XML に入れる文字はすべてエスケープする

**完了条件:** Word・Google ドキュメント・iPhone の「ファイル」アプリで開けること

---

### Issue #48: スマホの共有ボタン
**ストーリーポイント: 2**　**Dependencies: #47**

**タスク:**
- [ ] Web Share API（`navigator.share`）で、全文のテキスト、または .txt / .md ファイルを LINE・メモ・Google ドライブなどへ送る
- [ ] `navigator.canShare` で使えない環境（多くの PC のブラウザ）ではボタンを出さない
- [ ] 共有を途中でやめた（`AbortError`）ときは何も表示しない

**完了条件:** iPhone と Android で、LINE とメモアプリに送れること

---

### Issue #49: 全文検索
**ストーリーポイント: 3**　**Dependencies: #48**

**タスク:**
- [ ] 録音一覧に検索ボックス（タイトルと全文が対象）
- [ ] `ILIKE` と `sanitize_sql_like` で検索し、#11 の `pg_trgm` の GIN インデックスを使う
- [ ] 結果のカードに、見つかった前後の約80文字を表示し、検索語を `<mark>` で囲む（文字はエスケープしてから囲む）
- [ ] 一覧のクエリで `transcript_text` を全部読み込まない（前後の文字だけを SQL で切り出す）

**完了条件:** 2文字以上の語で録音を探せ、見つかった場所が分かること

---

### Issue #50: Sentry（エラー監視）
**ストーリーポイント: 2**　**Dependencies: #49**

**タスク:**
- [ ] `sentry-ruby` / `sentry-rails`（`SENTRY_DSN` は環境変数・本番だけ有効）
- [ ] `send_default_pii = false`・`before_send` でリクエストの本文とパラメータを送らない
- [ ] ブラウザ側の SDK は入れない（自分用のため、サーバー側だけで十分）

**完了条件:** 本番でわざと起こしたエラーが Sentry に届き、利用者の文章が含まれていないこと

---

### Issue #51: セキュリティ対策
**ストーリーポイント: 3**　**Dependencies: #50**

**タスク:**
- [ ] Brakeman 0件・`bundle-audit` 0件
- [ ] gem を更新したら `git diff Gemfile.lock` で版が下がっていないことを確認。GoodJob はマイナー更新でも `good_job:update` のマイグレーションが要ることがある
- [ ] すべての `find` が `current_user` 経由であることを grep で確認（録音・テンプレート・連携）
- [ ] アップロード：中身による形式判定・ファイル名をパスに使わない・ffmpeg をシェル経由で呼ばない
- [ ] rack-attack でログイン・アカウント作成・アップロードの回数制限
- [ ] `/up` は rack-attack の `safelist` に入れ、ヘルスチェックで Neon（DB）に触れないことを確認する

**完了条件:** 上記がすべて確認できていること

---

### Issue #52: エラーページ・フラッシュ
**ストーリーポイント: 2**　**Dependencies: #51**

**タスク:**
- [ ] 404 / 422 / 500 のカスタムページ（`format.any { head status, content_type: "text/plain" }` を含める）
- [ ] `rescue_from` は `StandardError` を一番先に、個別のエラーを後ろに書く（あとに書いたものほど先に調べられるため。technical-notes 229）
- [ ] 古い画面からの送信（CSRF トークンのずれ）は、フォームなら案内付きで元の画面へ、`fetch` なら 422 と `X-Stale-Page` ヘッダーを返し、画面を一番上から表示し直して案内を出す

**完了条件:** エラー時に分かりやすいページが表示されること

---

### Issue #53: レスポンシブ・アクセシビリティ
**ストーリーポイント: 3**　**Dependencies: #52**

**タスク:**
- [ ] タップ領域 44px・入力欄 16px 以上（iPhone で拡大されないように）
- [ ] スキップリンク・`aria-current`・フォーカスリング・進捗バーの `role="progressbar"`・モーダルとハンバーガーメニューのフォーカス管理（開いている間は中だけを Tab で移動）と Esc で閉じる
- [ ] `docs/design/koelog_ui_sp.html` のモックアップと実際の画面を見比べる

**完了条件:** スマホで全ページが操作でき、キーボードだけで主要操作ができること

<br>

---

<br>

## Week 8: 総合テスト・本番確認・完了判定（20SP）

<br>

### Issue #54: 統合テスト（全体）
**ストーリーポイント: 4**　**Dependencies: #53**

**タスク:**
- [ ] 作成 → アップロード → 分割 → 文字起こし（API はスタブ）→ 完了 → コピー → 編集 → 各形式のダウンロード → 検索 → 削除
- [ ] 話者識別モード → 話者名の変更 → Groq への切り替え
- [ ] 429 で待機して再開・API 失敗・中断の検出
- [ ] 修正前のコードで新しいテストが失敗することを `git stash` で確認してから信じる

**完了条件:** 主要フローのテストが通ること

---

### Issue #55: VP-20 実機での検証
**ストーリーポイント: 2**　**Dependencies: #54**

**タスク:**
- [ ] VP-20 の4つの録音形式で同じ会話を録り、文字起こしの精度・処理時間・ファイルサイズを記録
- [ ] 胸ポケット録音（Anti-Rustle Filter あり / なし）・会議モードでの比較
- [ ] 同じ録音を `whisper-large-v3` と `whisper-large-v3-turbo` で文字起こしし、議事録にしたときの差を比べる
- [ ] 結果を `docs/vp20_verification.md` にまとめ、README に推奨設定を書く

**完了条件:** 推奨の録音設定が根拠つきで決まっていること

---

### Issue #56: パフォーマンス確認
**ストーリーポイント: 2**　**Dependencies: #55**

**タスク:**
- [ ] Bullet（N+1・不要な includes）
- [ ] 一覧・検索で `transcript_text` を全部読み込まない
- [ ] 2時間の録音の処理中に、メモリが 512MB を超えないことを確認（Render の無料プランでは、Metrics のメモリを見られないため、次の2つで確かめる。超える場合は `WEB_CONCURRENCY=1` を検討）
  - 手元で本番イメージを `--memory=512m --cpus=0.1` で起動し、処理中の使用量を `docker stats` で見る
  - 本番で処理したあと、Render の Events と Logs に、処理中の再起動がないことを見る

**完了条件:** 一覧のクエリ数が録音の件数に比例しないこと

---

### Issue #57: 本番環境への最終デプロイと動作確認
**ストーリーポイント: 3**　**Dependencies: #56**

**タスク:**
- [ ] 環境変数（`GROQ_API_KEY`・`GEMINI_API_KEY`・`ALLOWED_EMAILS`・Google / LINE・`SENTRY_DSN`）の確認・マイグレーション
- [ ] 本番で 5分・1時間・2時間の録音（通常モード）と、30分の録音（話者識別モード）を処理し、完了まで確認
- [ ] Google・LINE ログインを本番の URL で確認
- [ ] Neon の Compute 使用量（CU-時間）を確認（常時起動の ping は入れない）

**完了条件:** 本番で全機能が動くこと

---

### Issue #58: README とドキュメント整備
**ストーリーポイント: 2**　**Dependencies: #57**

**タスク:**
- [ ] 機能一覧・セットアップ手順（環境変数の一覧と取り方）・使い方・スクリーンショット・技術スタック
- [ ] 既知の制約（Render のスリープ・無料枠・処理中の再起動・話者番号のずれ）を明記
- [ ] 画面遷移図・ER図・`docs/design/` の HTML を実装に合わせて更新
- [ ] 「コア体験」「技術選定の理由」「ER図の設計意図」「作らない機能とその理由」が実装と合っているか見直す
- [ ] 使ってみて直したこと・直さなかったこと（`feedback` の Issue）を README にまとめる

**完了条件:** README だけで使い方と制約が分かること

---

### Issue #59: 画面操作チェックリストの作成
**ストーリーポイント: 2**　**Dependencies: #58**

**タスク:**
- [ ] `docs/manual_check.md` に、全画面の操作手順と期待する結果を表で書く（ログイン前・3つのログイン方法・エラー・スマホ・他人のデータへのアクセス）
- [ ] VP-20 の実ファイル（短い録音・1時間・2時間・話者識別）での確認手順を入れる
- [ ] 待ち時間（何秒・何分待つか）と操作の順番まで書く（HabitFlow の教訓）

**完了条件:** チェックリストだけを見て、同じ手順で確認できること

---

### Issue #60: 自動テストの最終確認
**ストーリーポイント: 1**　**Dependencies: #59**

**タスク:**
- [ ] `db:environment:set RAILS_ENV=development` → `db:test:prepare` → `bin/rails test` を実行し、全件緑を確認
- [ ] Brakeman 0件・`bundle-audit` 0件
- [ ] テストの件数と結果・カバレッジ（SimpleCov の %）を README に記録。カバレッジの数字ではなく、テストのない重要な処理がないかを `coverage/index.html` で確認する

**完了条件:** 0 failures / 0 errors / 0 skips であること

---

### Issue #61: 最終バグ修正バッファ
**ストーリーポイント: 3**　**Dependencies: #60**

---

### Issue #62: 完了判定
**ストーリーポイント: 1**　**Dependencies: #61**

**タスク:**
- [ ] 本番環境で `docs/manual_check.md` の全項目を実施し、結果（OK / NG・日付）を記録
- [ ] 自動テストを最後にもう一度実行
- [ ] GitHub Releases で v1.0.0 を作る（v0.1.0 からの変更点のまとめ）

**完了条件:** 自動テストがすべて通り、画面操作チェックがすべて OK であること（どちらかに NG があれば #61 に戻って直す）

<br>

---

<br>

## ストーリーポイント集計

<br>

| 週 | 内容 | Issue | SP | 累計 |
|:---|:---|:---|:---:|:---:|
| Week 1 | 環境構築・認証・デプロイ | #1〜#9 | 20 | 20 |
| Week 2 | アップロード・音声の分割 | #10〜#17 | 20 | 40 |
| Week 3 | 文字起こし・進捗表示 | #18〜#23 | 20 | 60 |
| Week 4 | 結果の表示・出力（ここから使い始める） | #24〜#31 | 20 | 80 |
| Week 5 | Google・LINE ログイン・設定・議事録プロンプト | #32〜#38 | 20 | 100 |
| Week 6 | 話者識別モード | #39〜#45 | 20 | 120 |
| Week 7 | 出力形式・検索・品質 | #46〜#53 | 20 | 140 |
| Week 8 | 総合テスト・本番確認・完了判定 | #54〜#62 | 20 | 160 |

<br>

## 作らないもの

<br>

| 機能 | 理由 |
|:---|:---|
| アプリ内での録音・リアルタイム文字起こし | 録音はボイスレコーダー（VP-20 など）で行い、本アプリは録音済みファイルの文字起こしだけを扱う |
| ランディングページ・利用規約・プライバシーポリシー | 自分用で、許可したアカウントしか使えないため |
| パスワード再設定（メール送信） | Google・LINE でもログインできれば困らない。メール送信サービスの設定が要らない |
| 退会 | 自分用のため。録音は1件ずつ削除できる |
| デモデータ（seeds） | 自分の実際の録音で確認するため |
| タグ付け・失敗したチャンクだけの再実行・固有名詞の登録・PWA | 使ってみて必要になったら追加する（そのときに ISSUE を足す） |
