require "test_helper"

class RecordingsControllerTest < ActionDispatch::IntegrationTest
  teardown do
    FileUtils.rm_rf(Rails.configuration.x.tmp_upload_root)
    FileUtils.rm_rf(Rails.configuration.x.tmp_audio_root)
  end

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
    assert_card(unknown) { assert_select "p", text: "失敗：予期しないエラーが起きました" }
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
    assert_select "main a[href=?]", new_recording_path, text: "最初の録音をアップロード"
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
  end

  # 自動の更新は #23 で作るので、それまでは読み込み直すように案内する
  test "待機中と変換中の詳細には、今の段階と案内を表示し、進捗バーは出さない" do
    log_in_as(users(:mahi))

    { uploaded: "待機中", splitting: "音声を変換しています" }.each do |status, heading|
      get recording_path(create_recording(status:))
      assert_select "section h2", text: heading
      assert_select "section p", text: /ページを読み込み直すと、進み具合が分かります/
      assert_select "[role=progressbar]", count: 0
    end
  end

  test "文字起こし中の詳細には、終わった数・割合・進捗バーを表示する" do
    log_in_as(users(:mahi))
    get recording_path(recordings(:processing))

    assert_select "section h2", text: "文字起こし中（4 / 10）"
    assert_select "section span", text: "40%"
    assert_select "section p", text: /ページを読み込み直すと、進み具合が分かります/
    assert_select "section [role=progressbar][aria-valuenow='40']", count: 1
  end

  test "完了した録音の詳細には、進み具合を表示しない" do
    log_in_as(users(:mahi))
    get recording_path(recordings(:meeting))

    assert_select "main section", count: 0
  end

  test "失敗した録音の詳細に、理由を表示する" do
    failed = create_recording(status: :failed, error_code: "invalid_audio")
    unknown = create_recording(status: :failed)
    log_in_as(users(:mahi))

    get recording_path(failed)
    assert_select "section p", text: "ファイルを読み込めませんでした"
    get recording_path(unknown)
    assert_select "section p", text: "予期しないエラーが起きました"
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

  # --- アップロード（#14） ---

  test "未ログインでは、アップロードの画面を開けず、録音も作れない" do
    get new_recording_path
    assert_redirected_to login_path(redirect_to: new_recording_path)

    assert_no_difference -> { Recording.count } do
      post recordings_path, params: { recording: { title: "タイトル" }, upload_token: uploaded_file.token }
    end
    assert_redirected_to login_path
  end

  test "アップロードの画面に、ファイル・タイトル・録音日の欄がある" do
    log_in_as(users(:mahi))
    get new_recording_path

    assert_response :success
    # 「戻る」で、使い終わったファイル名の残った画面を出さない
    assert_select "meta[name=turbo-cache-control][content=no-cache]"
    assert_select "form[action='/recordings'][data-controller=upload]" do
      # name があると、フォームで音声をもう一度送ってしまう
      assert_select "input[type=file][accept='.mp3,.wav']:not([name])", count: 1
      assert_select "input[name='recording[title]'][required]"
      assert_select "input[name='recording[recorded_on]'][type=date]"
      # 終わるまでの目安は、1時間以上かかるファイルを選んだときだけ JavaScript で出す
      assert_select "[data-upload-target=estimate][hidden]", count: 1
      assert_select "a[href=?]", recordings_path, text: "キャンセル"
    end
  end

  test "送り終えた音声で録音を作り、音声を録音のフォルダへ移して、詳細ページへ移る" do
    log_in_as(users(:mahi))
    upload = uploaded_file
    assert_difference -> { users(:mahi).recordings.count }, 1 do
      post recordings_path, params: { recording: { title: "12/8 定例会議", recorded_on: "2026-12-08" }, upload_token: upload.token }
    end

    recording = users(:mahi).recordings.for_list.first
    assert_redirected_to recording_path(recording)
    assert_equal "アップロードしました", flash[:notice]
    assert recording.uploaded?
    assert_equal [ "12/8 定例会議", Date.new(2026, 12, 8), "251208_0012.MP3", "audio/mpeg", file_fixture("short.mp3").size ],
                 [ recording.title, recording.recorded_on, recording.original_filename, recording.content_type, recording.byte_size ]
    assert_equal file_fixture("short.mp3").binread, recording.tmp_audio_dir.join("original.mp3").binread
    assert_nil AudioUpload.find(user: users(:mahi), token: upload.token)

    # 長さは、送った直後の詳細ページにもう出ている（#15）
    follow_redirect!
    assert_select "main p", text: "録音日 2026/12/08 ・ 1秒 ・ 251208_0012.MP3"
  end

  test "壊れた音声なら、「アップロードしました」を出さず、失敗の理由を表示する" do
    log_in_as(users(:mahi))
    upload = AudioUpload.start(user: users(:mahi), filename: "broken.mp3", byte_size: BROKEN_MP3.bytesize)
    upload.append(StringIO.new(BROKEN_MP3), offset: 0, length: BROKEN_MP3.bytesize)
    # 先に画面を開き、「ログインしました」の知らせを消しておく
    get new_recording_path
    post recordings_path, params: { recording: { title: "壊れた録音" }, upload_token: upload.token }

    assert_redirected_to recording_path(users(:mahi).recordings.for_list.first)
    assert_nil flash[:notice]
    follow_redirect!
    assert_select "main span", text: "失敗"
    assert_select "section p", text: "ファイルを読み込めませんでした"
  end

  test "タイトルのエラーでは、送った音声を残し、送り直さずに済むようにする" do
    log_in_as(users(:mahi))
    upload = uploaded_file
    assert_no_difference -> { Recording.count } do
      post recordings_path, params: { recording: { title: "" }, upload_token: upload.token }
    end

    assert_response :unprocessable_content
    assert_select "p", text: "タイトルを入力してください"
    assert_select "input[type=hidden][name=upload_token][value=?]", upload.token
    assert_select "[data-upload-target=chosen]:not([hidden])", text: /251208_0012.MP3/

    post recordings_path, params: { recording: { title: "直したタイトル" }, upload_token: upload.token }
    assert_redirected_to recording_path(users(:mahi).recordings.for_list.first)
  end

  test "音声がない・途中まで・ほかの人のものなら、ファイルを選ぶように案内する" do
    log_in_as(users(:mahi))
    unfinished = AudioUpload.start(user: users(:mahi), filename: "a.mp3", byte_size: 10)
    others = uploaded_file(user: users(:google_only))

    [ nil, unfinished.token, others.token ].each do |upload_token|
      assert_no_difference -> { Recording.count } do
        post recordings_path, params: { recording: { title: "タイトル" }, upload_token: }
      end
      assert_response :unprocessable_content
      assert_select "#upload_file_error", text: "音声ファイルを選んでください"
      assert_select "input[name=upload_token][value]", count: 0
    end
  end

  private

  # short.mp3 を送り終えた状態にする
  def uploaded_file(user: users(:mahi))
    path = file_fixture("short.mp3")
    AudioUpload.start(user:, filename: "251208_0012.MP3", byte_size: path.size).tap do |upload|
      path.open("rb") { |io| upload.append(io, offset: 0, length: path.size) }
    end
  end

  # テスト中は前のクエリの結果が使い回されて、数が少なく出ることがあるので、先に消しておく
  def assert_index_queries(count, recordings:)
    ActiveRecord::Base.lease_connection.clear_query_cache
    assert_queries_count(count) { get recordings_path }
    assert_select "li[id^=recording_]", count: recordings
  end
end
