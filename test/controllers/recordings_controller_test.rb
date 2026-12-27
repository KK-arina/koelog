require "test_helper"

class RecordingsControllerTest < ActionDispatch::IntegrationTest
  # 一覧に出す録音を足す（users(:mahi) には、フィクスチャの meeting と processing がある）
  def create_recording(user: users(:mahi), **attrs)
    user.recordings.create!({ title: "追加の録音", original_filename: "261226_0001.MP3", content_type: "audio/mpeg", byte_size: 1_000 }.merge(attrs))
  end

  # その録音のカードの中だけを調べる
  def assert_card(recording, &block)
    assert_select "li#recording_#{recording.id}", count: 1, &block
  end

  test "未ログインなら、戻り先を付けてログイン画面へ移る" do
    get recordings_path

    assert_redirected_to login_path(redirect_to: "/recordings")
  end

  test "自分の録音だけを、新しい順に表示する" do
    create_recording(title: "昨日の録音", created_at: 1.day.ago)
    create_recording(title: "明日の録音", created_at: 1.day.from_now)
    create_recording(title: "ほかの人の録音", user: users(:google_only))
    log_in_as(users(:mahi))
    get recordings_path

    assert_response :success
    titles = css_select("li h2").map { |heading| heading.text.squish }
    assert_equal 4, titles.size
    assert_equal "明日の録音", titles.first
    assert_equal "昨日の録音", titles.last
    assert_not_includes response.body, "ほかの人の録音"
  end

  test "完了した録音は、録音日・長さ・「完了」を表示し、進捗バーは出さない" do
    log_in_as(users(:mahi))
    get recordings_path

    assert_card(recordings(:meeting)) do
      assert_select "p", text: "録音日 2026/12/08 ・ 1時間32分"
      assert_select "span", text: "完了"
      assert_select "[role=progressbar]", count: 0
    end
  end

  test "文字起こし中の録音は、終わった数と進捗バーを表示する" do
    log_in_as(users(:mahi))
    get recordings_path

    assert_card(recordings(:processing)) do
      assert_select "span", text: /文字起こし中\s+4\/10/
      assert_select "[role=progressbar][aria-valuenow='40']"
    end
  end

  test "失敗した録音は、録音日の代わりに理由を表示する" do
    failed = create_recording(status: :failed, error_code: "invalid_audio", recorded_on: "2026-12-20")
    unknown = create_recording(status: :failed)
    log_in_as(users(:mahi))
    get recordings_path

    assert_card(failed) do
      assert_select "p", text: "失敗：ファイルを読み込めませんでした"
      assert_select "span", text: "失敗"
    end
    assert_card(unknown) { assert_select "p", text: "失敗：文字起こしできませんでした" }
  end

  test "話者識別の録音にだけ、印を付ける" do
    speaker = create_recording(transcription_mode: :speaker)
    log_in_as(users(:mahi))
    get recordings_path

    assert_select "h2 span", text: "話者識別", count: 1
    assert_card(speaker) { assert_select "h2 span", text: "話者識別" }
  end

  test "タイトルの HTML は、そのまま文字として表示する" do
    recording = create_recording(title: "<b>太字</b>")
    log_in_as(users(:mahi))
    get recordings_path

    assert_card(recording) { assert_select "h2 b", count: 0 }
    assert_includes response.body, "&lt;b&gt;太字&lt;/b&gt;"
  end

  test "録音が0件なら、案内を表示する" do
    users(:mahi).recordings.destroy_all
    log_in_as(users(:mahi))
    get recordings_path

    assert_response :success
    assert_select "h2", text: "まだ録音がありません"
    assert_select "li[id^=recording_]", count: 0
    # アップロードの画面は #14 で作るので、まだ押せない表示
    assert_select "main span[role=link][aria-disabled=true]", text: "最初の録音をアップロード"
  end

  # ログイン中の利用者を探す1回と、録音を探す1回だけ。件数に比例して増えない
  test "録音が2件でも10件でも、クエリは2回" do
    log_in_as(users(:mahi))
    assert_index_queries(2, recordings: 2)

    8.times { |i| create_recording(title: "録音#{i}") }
    assert_index_queries(2, recordings: 10)
  end

  test "一覧では、長い全文（transcript_text）を読み込まない" do
    log_in_as(users(:mahi))

    assert_no_queries_match(/transcript_text/) { get recordings_path }
    assert_response :success
  end

  # --- 詳細（#14） ---

  test "一覧のカードから、詳細ページへ移れる" do
    log_in_as(users(:mahi))
    get recordings_path

    assert_card(recordings(:meeting)) do
      assert_select "h2 a[href=?]", recording_path(recordings(:meeting)), text: "12/8 定例会議"
    end
  end

  test "詳細に、タイトル・状態・録音日・長さ・元ファイル名を表示する" do
    log_in_as(users(:mahi))
    get recording_path(recordings(:meeting))

    assert_response :success
    assert_select "h1", text: "12/8 定例会議"
    assert_select "main span", text: "完了"
    assert_select "main p", text: "録音日 2026/12/08 ・ 1時間32分 ・ 261208_0012.MP3"
    assert_select "main a[href=?]", recordings_path, text: /一覧に戻る/
  end

  test "録音日と長さがなければ、詳細には元ファイル名だけを表示する" do
    recording = create_recording
    log_in_as(users(:mahi))
    get recording_path(recording)

    assert_select "main p", text: "261226_0001.MP3"
    assert_select "h2", text: "音声を受け取りました"
  end

  test "失敗した録音の詳細に、理由を表示する" do
    failed = create_recording(status: :failed, error_code: "invalid_audio")
    unknown = create_recording(status: :failed)
    log_in_as(users(:mahi))

    get recording_path(failed)
    assert_select "section p", text: "ファイルを読み込めませんでした"
    get recording_path(unknown)
    assert_select "section p", text: "文字起こしできませんでした"
  end

  test "ほかの人の録音と、ない録音の詳細は 404" do
    other = create_recording(user: users(:google_only))
    log_in_as(users(:mahi))

    get recording_path(other)
    assert_response :not_found
    get recording_path(id: 0)
    assert_response :not_found
  end

  test "未ログインで詳細を開くと、戻り先を付けてログイン画面へ移る" do
    get recording_path(recordings(:meeting))

    assert_redirected_to login_path(redirect_to: recording_path(recordings(:meeting)))
  end

  private

  # テスト中は前のクエリの結果が使い回されて、数が少なく出ることがあるので、先に消しておく
  def assert_index_queries(count, recordings:)
    ActiveRecord::Base.lease_connection.clear_query_cache
    assert_queries_count(count) { get recordings_path }
    assert_select "li[id^=recording_]", count: recordings
  end
end
