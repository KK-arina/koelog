# KoeLog ER図・テーブル定義書

> 作成するテーブルは **5つ** です（GoodJob・solid_cable が自動で作るテーブルは除く）。<br>
> 自分用のアプリなので、MVP と本リリースに分けません。話者識別・検索に使う列も、recordings・transcription_chunks を作るとき（#11・#12）に一緒に作ります。prompt_templates は #35 で作ります。<br>
> ログインは「メールアドレス＋パスワード」「Google」「LINE」の3方式で、どれも **許可したアカウントだけ** が使えます。

<br>

---

<br>

## 1. ER図

<br>

```mermaid
erDiagram
    users ||--o{ user_identities : "has many"
    users ||--o{ recordings : "has many"
    users ||--o{ prompt_templates : "has many"
    recordings ||--o{ transcription_chunks : "has many"

    users {
        bigint id PK
        string name "NOT NULL, 50文字まで"
        string email UK "NOT NULL, 小文字で保存"
        string password_digest "NULL可（Google で作った人）"
        datetime created_at "NOT NULL"
        datetime updated_at "NOT NULL"
    }

    user_identities {
        bigint id PK
        bigint user_id FK "NOT NULL"
        string provider "NOT NULL, google_oauth2 / line_v2_1"
        string uid "NOT NULL"
        datetime created_at "NOT NULL"
        datetime updated_at "NOT NULL"
    }

    prompt_templates {
        bigint id PK
        bigint user_id FK "NOT NULL"
        string name "NOT NULL, 50文字まで"
        text body "NOT NULL, 4000文字まで"
        integer position "NOT NULL, default 0"
        boolean is_default "NOT NULL, default false"
        datetime created_at "NOT NULL"
        datetime updated_at "NOT NULL"
    }

    recordings {
        bigint id PK
        bigint user_id FK "NOT NULL"
        string title "NOT NULL, 100文字まで"
        date recorded_on "NULL可, 録音日"
        string original_filename "NOT NULL"
        string content_type "NOT NULL"
        bigint byte_size "NOT NULL"
        decimal duration_seconds "NULL可, ffprobe で取得"
        integer transcription_mode "NOT NULL, default 0"
        integer status "NOT NULL, default 0"
        integer chunks_count "NOT NULL, default 0"
        integer completed_chunks_count "NOT NULL, default 0"
        text transcript_text "NULL可, 全文（編集可）"
        datetime transcript_edited_at "NULL可"
        jsonb speaker_names "NOT NULL, default {}"
        string error_code "NULL可"
        datetime resume_at "NULL可, 無料枠待ちの再開予定"
        datetime processing_started_at "NULL可"
        datetime completed_at "NULL可"
        datetime audio_purged_at "NULL可, 一時音声がないと確かめた日時"
        datetime created_at "NOT NULL"
        datetime updated_at "NOT NULL"
    }

    transcription_chunks {
        bigint id PK
        bigint recording_id FK "NOT NULL"
        integer position "NOT NULL, 0始まり"
        decimal start_seconds "NOT NULL"
        decimal duration_seconds "NOT NULL"
        integer engine "NOT NULL, default 0"
        integer status "NOT NULL, default 0"
        integer attempts "NOT NULL, default 0"
        text text "NULL可, チャンクの文字起こし"
        jsonb segments "NOT NULL, default []"
        string asr_model "NULL可"
        string error_code "NULL可"
        datetime transcribed_at "NULL可"
        datetime created_at "NOT NULL"
        datetime updated_at "NOT NULL"
    }
```

<br>

---

<br>

## 2. テーブル定義

<br>

### 2-1. users（利用者）

<br>

| カラム名 | 型 | NULL | デフォルト | 説明 |
|:---|:---|:---|:---|:---|
| id | bigint | NOT NULL | auto | 主キー |
| name | string(50) | NOT NULL | - | ユーザー名 |
| email | string(255) | NOT NULL | - | ログイン ID（保存前に前後の空白を除いて小文字化）。メール・Google のどちらで作っても、許可したメールが入る |
| password_digest | string | NULL | - | `has_secure_password`（bcrypt）。Google だけで作った人は NULL |
| created_at / updated_at | datetime | NOT NULL | - | |

<br>

**インデックス:** `UNIQUE (email)`<br>
**バリデーション:** name 必須・50文字以内 / email 必須・255文字以内・形式・一意（`normalizes` で前後の空白を除いて小文字にしてから保存するので、大文字と小文字の違いでは重複しない）・`ALLOWED_EMAILS` に入っていること（`AllowedEmail.allowed?`。作るときとメールを変えるときだけ調べるので、あとで許可リストから外しても名前などの変更は失敗しない）/ password は /signup（`save(context: :signup)`）とパスワードの変更・設定（`context: :password_change`、#34）だけ必須。Google で作るとき（#32）は context を付けないので、パスワードなしで作れる。パスワードを入れたとき（作成時と変更時）だけ、8文字以上・72バイト以内（bcrypt の上限。日本語は1文字3バイト）・確認用と一致を調べる。`has_secure_password validations: false, reset_token: false` にして、必要な検証を自分で書く（`validations: false` では72バイトの検証も止まる。パスワード再設定は作らないので、再設定のトークンも付けない）

<br>

**設計のポイント:**
- **登録できるのは、環境変数 `ALLOWED_EMAILS` に書いたメールアドレスだけ。** 自分用のアプリで、Groq の無料枠もアプリ全体で共有のため（許可リストは DB ではなく環境変数に置く。管理画面が要らない）<br>
- 利用規約・プライバシーポリシーを置かないため、HabitFlow の `terms_agreed_at` に当たる列は作らない<br>
- HabitFlow では Google ログイン追加時に `password_digest` の NOT NULL を外すマイグレーションが必要になった（technical-notes 98）。KoeLog は `password_digest` を最初から NULL 可にする<br>
- `email` は NOT NULL にする。メール・Google のどちらで作っても許可したメールが入り、LINE からはアカウントを作らないため、空になる場面がない（HabitFlow で LINE がメールを返さずに詰まった問題〔technical-notes 101〕は起きない）<br>
- 列名は `has_secure_password` が使う `password_digest`（HabitFlow の MVP 設計書の `encrypted_password` は間違いだった）

<br>

---

<br>

### 2-2. user_identities（Google・LINE の連携）

<br>

| カラム名 | 型 | NULL | デフォルト | 説明 |
|:---|:---|:---|:---|:---|
| id | bigint | NOT NULL | auto | 主キー |
| user_id | bigint | NOT NULL | - | 外部キー（ON DELETE CASCADE） |
| provider | string(30) | NOT NULL | - | `google_oauth2` / `line_v2_1`（omniauth のストラテジー名） |
| uid | string(255) | NOT NULL | - | 各サービスの利用者 ID |
| created_at / updated_at | datetime | NOT NULL | - | |

<br>

**インデックス:** `UNIQUE (provider, uid)` / `UNIQUE (user_id, provider)`（1人につき各サービス1つまで）<br>
`UNIQUE (user_id, provider)` の先頭列が `user_id` なので、`t.references :user` に `index: false` を付ける<br>
**バリデーション:** provider は `google_oauth2` / `line_v2_1` のどちらか・uid 必須・255文字以内。DB の2つの UNIQUE と同じ条件をモデルでも調べ、DB の例外ではなく日本語のエラーで返す

<br>

**設計のポイント:**
- HabitFlow は `users.provider` / `users.uid` の列で持っていたため、1人が Google と LINE の **両方** を紐付けられなかった。別テーブルにすることで、1つのアカウントにメール・Google・LINE をすべて紐付けられる<br>
- **Google：** 連携済みならログイン。未連携でも `email_verified` が true で `ALLOWED_EMAILS` に入っているメールなら、同じメールのアカウントに連携してログイン（なければ作成）<br>
- **LINE：** 設定画面で連携済みのアカウントだけログインできる。LINE からは新しいアカウントを作らず、同じメールの既存アカウントにも自動で統合しない（HabitFlow technical-notes 221）<br>
- **最後のログイン手段は解除できない**（パスワードなし・連携1つの状態で、その連携は外せない）

<br>

---

<br>

### 2-3. prompt_templates（議事録プロンプト）

<br>

| カラム名 | 型 | NULL | デフォルト | 説明 |
|:---|:---|:---|:---|:---|
| id | bigint | NOT NULL | auto | 主キー |
| user_id | bigint | NOT NULL | - | 外部キー（ON DELETE CASCADE） |
| name | string(50) | NOT NULL | - | 例：「会議用」「講義用」「1on1 用」 |
| body | text | NOT NULL | - | プロンプト本文（4,000文字まで）。コピー時はこのあとにタイトル・録音日・長さ・全文が続く |
| position | integer | NOT NULL | 0 | 並び順 |
| is_default | boolean | NOT NULL | false | 「議事録プロンプト付きでコピー」で使う既定のテンプレート |
| created_at / updated_at | datetime | NOT NULL | - | |

<br>

**インデックス:**
```sql
INDEX index_prompt_templates_on_user_id_and_position (user_id, position)
UNIQUE INDEX index_prompt_templates_on_user_id_where_default (user_id) WHERE is_default   -- 既定は1人1つ
```

`(user_id, position)` の先頭列が `user_id` なので、`t.references :user` に `index: false` を付ける

<br>

**設計のポイント:**
- アカウント作成時に3つ（会議用〔既定〕・講義用・1on1 用）を作る<br>
- 既定を変えるときは、トランザクションの中で古い既定を外してから新しい既定を付ける（部分ユニークインデックスに引っかからない順番）<br>
- 最後の1つは削除させない。既定を削除したら、一番上のテンプレートを既定にする

<br>

---

<br>

### 2-4. recordings（録音）

<br>

| カラム名 | 型 | NULL | デフォルト | 説明 |
|:---|:---|:---|:---|:---|
| id | bigint | NOT NULL | auto | 主キー |
| user_id | bigint | NOT NULL | - | 外部キー（ON DELETE CASCADE） |
| title | string(100) | NOT NULL | - | 例：「12/8 定例会議」 |
| recorded_on | date | NULL | - | 録音日（任意） |
| original_filename | string(255) | NOT NULL | - | VP-20 のファイル名（例：`251208_0012.MP3`）。表示だけに使い、保存先のパスには使わない |
| content_type | string(100) | NOT NULL | - | ファイルの中身から判定した形式（`audio/mpeg` / `audio/wav`） |
| byte_size | bigint | NOT NULL | - | 元ファイルのサイズ |
| duration_seconds | decimal(10,2) | NULL | - | 録音の長さ（ffprobe で取得後に保存） |
| transcription_mode | integer | NOT NULL | 0 | enum：standard(0)：通常（Groq）/ speaker(1)：話者識別（Gemini） |
| status | integer | NOT NULL | 0 | enum：uploaded(0) / splitting(1) / transcribing(2) / completed(3) / failed(4) |
| chunks_count | integer | NOT NULL | 0 | 分割数 |
| completed_chunks_count | integer | NOT NULL | 0 | 完了したチャンク数（`update_counters` の DB 側計算で加算し、`updated_at` も変える） |
| transcript_text | text | NULL | - | 全文。完了時に各チャンクを結合して作り、利用者が編集できる。話者識別モードでは「話者1：…」の行になる |
| transcript_edited_at | datetime | NULL | - | 利用者が最後に編集した日時 |
| speaker_names | jsonb | NOT NULL | `{}` | 話者名の付け替え（例：`{"spk_1": "山田", "spk_2": "田中"}`） |
| error_code | string(50) | NULL | - | 失敗の種類（`invalid_audio` / `ffmpeg_failed` / `api_error` / `interrupted` / `unknown`）。画面では日本語に変換して表示 |
| resume_at | datetime | NULL | - | 無料枠の上限で待っているときの再開予定時刻 |
| processing_started_at | datetime | NULL | - | 処理開始日時 |
| completed_at | datetime | NULL | - | 完了日時 |
| audio_purged_at | datetime | NULL | - | サーバーに一時音声がないと確かめた最初の日時（先に消えていたときも記録する） |
| created_at / updated_at | datetime | NOT NULL | - | |

<br>

**インデックス:**
```sql
INDEX index_recordings_on_user_id_and_created_at (user_id, created_at)   -- 一覧（新しい順）
INDEX index_recordings_on_status_and_updated_at (status, updated_at)     -- 止まった処理の検出
INDEX index_recordings_on_title_trgm USING gin (title gin_trgm_ops)                   -- 全文検索
INDEX index_recordings_on_transcript_text_trgm USING gin (transcript_text gin_trgm_ops) -- 全文検索
```

`(user_id, created_at)` の先頭列が `user_id` なので、`t.references :user` に `index: false` を付ける

<br>

**設計のポイント:**
- **音声ファイルは DB にも永続ストレージにも置かない。** `tmp/recordings/{id}/` に一時保存し（テストだけ `tmp/recordings_test/` の下）、完了・失敗・削除のいずれでも消す。完了・失敗のときは `audio_purged_at` に記録する（削除のときは行ごと消えるので記録しない）<br>
- **API のエラー本文やファイルの中身は保存しない。** `error_code` だけを保存し、画面の文言は `error_code` から作る（HabitFlow technical-notes 77・220 の教訓）<br>
- **削除は物理削除。** 会議の内容を扱うため、削除したら DB からも消す<br>
- **全文検索は `pg_trgm`。** 日本語は単語の区切りがないため、PostgreSQL 標準の全文検索ではなく、3文字ずつの組み合わせで探す `pg_trgm` の GIN インデックスと `ILIKE` を使う（Neon で使える拡張）。2文字以下の語はインデックスを使わずに探すが、自分の録音の件数なら問題ない。DB の文字の設定（`LC_CTYPE`）が `C` だと、エラーは出ないまま日本語でインデックスが効かなくなる（本番の Neon は `C.UTF-8`、開発は `en_US.utf8` で問題ない。`recording_test.rb` で確かめている）<br>
- **話者名の変更：** 全文を編集していなければ segments から作り直す。編集済みなら、行頭の「話者1：」だけを置き換える

<br>

---

<br>

### 2-5. transcription_chunks（文字起こしチャンク）

<br>

| カラム名 | 型 | NULL | デフォルト | 説明 |
|:---|:---|:---|:---|:---|
| id | bigint | NOT NULL | auto | 主キー |
| recording_id | bigint | NOT NULL | - | 外部キー（ON DELETE CASCADE） |
| position | integer | NOT NULL | - | 何番目のチャンクか（0始まり） |
| start_seconds | decimal(10,2) | NOT NULL | - | 録音全体の中での開始位置（秒） |
| duration_seconds | decimal(10,2) | NOT NULL | - | チャンクの長さ（秒）。通常モード600秒・話者識別モード1,800秒ごと。最後の残りが1秒未満なら前のチャンクに足すので、最大でそれより1秒弱長くなる。Groq の利用量の計算にも使う |
| engine | integer | NOT NULL | 0 | enum：groq(0) / gemini(1)。どちらの API で文字起こししたか |
| status | integer | NOT NULL | 0 | enum：pending(0) / processing(1) / completed(2) / failed(3) |
| attempts | integer | NOT NULL | 0 | API 呼び出しの試行回数 |
| text | text | NULL | - | このチャンクの文字起こし |
| segments | jsonb | NOT NULL | `[]` | `[{ "start": 612.4, "end": 616.0, "text": "…", "speaker": "spk_1" }]`。start / end は **録音全体での秒数** に変換して保存。`speaker` は話者識別モードだけ |
| asr_model | string(50) | NULL | - | 実際に使ったモデル（例：`whisper-large-v3`）。Groq の利用量をモデルごとに数えるときにも使う（#22） |
| error_code | string(50) | NULL | - | 失敗の種類 |
| transcribed_at | datetime | NULL | - | API で文字起こしした日時（利用量の計算に使う） |
| created_at / updated_at | datetime | NOT NULL | - | |

<br>

**インデックス:**
```sql
UNIQUE INDEX index_transcription_chunks_on_recording_id_and_position (recording_id, position)
INDEX index_transcription_chunks_on_engine_and_transcribed_at (engine, transcribed_at)   -- Groq の直近24時間・1時間の利用量の集計
```

**バリデーション:** position は0以上の整数 / start_seconds は0以上 / duration_seconds は0より大きい。`(recording_id, position)` の重複は、画面から入力しないのでモデルでは調べず、DB の UNIQUE だけで止める

<br>

> `t.references :recording` は自動で単独のインデックスを作るが、上の複合 UNIQUE インデックスの先頭列が `recording_id` なので不要。`index: false` を付けて重複インデックスを作らない（HabitFlow technical-notes 150）。user_identities・prompt_templates・recordings の `t.references :user` も同じ理由で `index: false` にする。

<br>

**設計のポイント:**
- **列名に `model_name` を使わない。** ActiveRecord の予約語のため `asr_model` にする（HabitFlow technical-notes 45）<br>
- **segments は jsonb にまとめる。** 2時間の録音で約1,000件になる発言を別テーブルにしても行数が増えるだけ。`default: [], null: false` を必ず付ける（technical-notes 151）<br>
- **API 利用量は専用テーブルを作らない。** `SUM(duration_seconds) WHERE engine = groq AND transcribed_at >= 24時間前` で計算する（Groq の上限はモデルごとなので、#22 で `asr_model` でも分ける）。日付が変わったときにリセットする cron が要らない（Render 無料プランでは深夜の cron が動かないため。technical-notes 176）。ちょうど24時間前のチャンクも含める。録音を削除するとチャンクも消えるので、実際より少なく出ることがあるが、そのときは Groq が返す 429 の `retry-after` に従って待てばよいので割り切る<br>
- **engine をチャンクごとに持つ理由：** 話者識別モードの途中で Gemini の無料枠を使い切ったとき、残りのチャンクを Groq に切り替えて続けるため。Groq の利用量の計算からも Gemini のチャンクを外せる

<br>

---

<br>

## 3. リレーションと削除の扱い

<br>

```
users (1) ──< (N) user_identities
users (1) ──< (N) prompt_templates
users (1) ──< (N) recordings (1) ──< (N) transcription_chunks
```

<br>

| モデル | 定義 |
|:---|:---|
| User | `has_many :user_identities, dependent: :delete_all` / `has_many :prompt_templates, -> { order(:position) }, dependent: :delete_all` / `has_many :recordings, dependent: :destroy` |
| UserIdentity | `belongs_to :user` |
| PromptTemplate | `belongs_to :user` |
| Recording | `belongs_to :user` / `has_many :transcription_chunks, -> { order(:position) }, dependent: :delete_all` / `after_destroy_commit :purge_tmp_audio!` |
| TranscriptionChunk | `belongs_to :recording` |

<br>

---

<br>

## 4. マイグレーション作成順

<br>

```bash
docker compose exec web bin/rails g model User name:string email:string:uniq password_digest:string
docker compose exec web bin/rails g model UserIdentity user:references provider:string uid:string
docker compose exec web bin/rails g migration EnablePgTrgm
docker compose exec web bin/rails g model Recording user:references title:string recorded_on:date original_filename:string content_type:string byte_size:bigint duration_seconds:decimal transcription_mode:integer status:integer chunks_count:integer completed_chunks_count:integer transcript_text:text transcript_edited_at:datetime speaker_names:jsonb error_code:string resume_at:datetime processing_started_at:datetime completed_at:datetime audio_purged_at:datetime
docker compose exec web bin/rails g model TranscriptionChunk recording:references position:integer start_seconds:decimal duration_seconds:decimal engine:integer status:integer attempts:integer text:text segments:jsonb asr_model:string error_code:string transcribed_at:datetime
docker compose exec web bin/rails g model PromptTemplate user:references name:string body:text position:integer is_default:boolean
```

<br>

生成後に必ず行うこと:
1. 各マイグレーションに `null: false`・`default:`・`limit:`・`precision: 10, scale: 2` と上記のインデックスを書き足す。`t.references` には4つとも `foreign_key: { on_delete: :cascade }` と `index: false` を付ける（`index: false` は、どのテーブルも複合インデックスの先頭が外部キーのため）<br>
2. `EnablePgTrgm` に `enable_extension "pg_trgm"` を書き、recordings の GIN インデックスより先に流す（上の順番で作れば先に流れる。逆だと `gin_trgm_ops` がないというエラーになる）<br>
3. `test/fixtures/*.yml` の `one: {}` を確認し、使わないなら `git rm` で削除する（NOT NULL 違反の予防。HabitFlow lessons-learned）。`g model` に `--no-fixture` を付ければ、はじめから作られない<br>
4. `db:migrate` → `db:environment:set RAILS_ENV=development` → `db:test:prepare` → `bin/rails test`
