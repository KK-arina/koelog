require "test_helper"

class TranscriptionChunkTest < ActiveSupport::TestCase
  # recordings(:meeting) にはチャンクのフィクスチャがないので、position が重ならない
  def build_chunk(**attrs)
    TranscriptionChunk.new({ recording: recordings(:meeting), position: 0, start_seconds: 0, duration_seconds: 600 }.merge(attrs))
  end

  # --- 作成・検証 ---

  test "作った直後は、待機中・Groq・試行0回で、segments は空" do
    chunk = build_chunk
    assert chunk.save
    chunk.reload
    assert chunk.pending?
    assert chunk.groq?
    assert_equal 0, chunk.attempts
    assert_equal [], chunk.segments
  end

  # DB には数字で入るので、あとから番号がずれると、保存済みのチャンクの意味が変わってしまう
  test "status と engine の番号は設計書のとおり" do
    assert_equal({ "pending" => 0, "processing" => 1, "completed" => 2, "failed" => 3 }, TranscriptionChunk.statuses)
    assert_equal({ "groq" => 0, "gemini" => 1 }, TranscriptionChunk.engines)
  end

  test "position は0以上の整数" do
    assert build_chunk(position: 0).valid?
    [ -1, 0.5, nil ].each do |value|
      chunk = build_chunk(position: value)
      assert_not chunk.valid?, "position: #{value.inspect}"
      assert chunk.errors.include?(:position)
    end
  end

  test "start_seconds は0以上" do
    assert build_chunk(start_seconds: 0).valid?
    [ -1, nil ].each do |value|
      chunk = build_chunk(start_seconds: value)
      assert_not chunk.valid?, "start_seconds: #{value.inspect}"
      assert chunk.errors.include?(:start_seconds)
    end
  end

  # 0.004 は小数2桁に丸められて 0 になる
  test "duration_seconds は0より大きい" do
    assert build_chunk(duration_seconds: 0.01).valid?
    [ 0, -1, 0.004, nil ].each do |value|
      chunk = build_chunk(duration_seconds: value)
      assert_not chunk.valid?, "duration_seconds: #{value.inspect}"
      assert chunk.errors.include?(:duration_seconds)
    end
  end

  # 画面から入力しないので、モデルでは調べず DB の UNIQUE で止める
  test "同じ録音に、同じ position のチャンクは作れない" do
    build_chunk.save!
    assert_raises(ActiveRecord::RecordNotUnique) { build_chunk.save! }
  end

  test "segments の初期値は、ほかのチャンクと共有しない" do
    chunk = build_chunk
    chunk.segments << { "start" => 0.0 }
    assert_equal [], build_chunk.segments
  end

  # --- 利用量 ---

  test "transcribed_since は、ちょうどその時刻を含み、それより前と未処理を含まない" do
    freeze_time do
      on_time = build_chunk(position: 0, transcribed_at: 24.hours.ago)
      too_old = build_chunk(position: 1, transcribed_at: 24.hours.ago - 1.second)
      not_yet = build_chunk(position: 2)
      [ on_time, too_old, not_yet ].each(&:save!)
      assert_equal [ on_time ], TranscriptionChunk.transcribed_since(24.hours.ago).to_a
    end
  end

  test "groq_usage_seconds_since は、Groq の期間内のチャンクだけを合計する" do
    freeze_time do
      build_chunk(position: 0, transcribed_at: 10.minutes.ago).save!
      build_chunk(position: 1, transcribed_at: 2.hours.ago, duration_seconds: 120.25).save!
      build_chunk(position: 2, transcribed_at: 10.minutes.ago, engine: :gemini, duration_seconds: 1800).save!
      assert_equal 600, TranscriptionChunk.groq_usage_seconds_since(1.hour.ago)
      assert_equal BigDecimal("720.25"), TranscriptionChunk.groq_usage_seconds_since(24.hours.ago)
    end
  end

  test "groq_usage_seconds_since は、1件もなければ nil ではなく 0" do
    assert_equal 0, TranscriptionChunk.groq_usage_seconds_since(1.hour.ago)
  end

  # 件数だけを数えると、全件を読み込んで Ruby で足すコードも1クエリで通るので、SUM であることも見る
  test "groq_usage_seconds_since は、SUM の1クエリで返る" do
    assert_queries_count(1) do
      assert_queries_match(/SELECT SUM\(/, count: 1) { TranscriptionChunk.groq_usage_seconds_since(24.hours.ago) }
    end
  end

  # --- 録音との関係 ---

  test "録音のチャンクは、作った順ではなく position の順に並ぶ" do
    [ 2, 0, 1 ].each { |position| build_chunk(position: position).save! }
    assert_equal [ 0, 1, 2 ], recordings(:meeting).transcription_chunks.map(&:position)
  end

  test "録音を削除すると、その録音のチャンクだけが消える" do
    other = build_chunk
    other.save!
    assert_difference("TranscriptionChunk.count", -10) { recordings(:processing).destroy }
    assert TranscriptionChunk.exists?(other.id)
  end

  test "フィクスチャのチャンクは、録音の件数・長さと合っている" do
    recording = recordings(:processing)
    chunks = TranscriptionChunk.where(recording: recording)
    assert_equal recording.chunks_count, chunks.count
    assert_equal recording.completed_chunks_count, chunks.completed.count
    assert_equal recording.duration_seconds, chunks.sum(:duration_seconds)
  end
end
