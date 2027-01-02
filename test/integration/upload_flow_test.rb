require "test_helper"

# 音声を送ってから、分けて切り出すまでを、画面と同じ順番で通しで確かめる（#17）。
# 途中のつなぎ目（保存する名前・長さ・フォルダ）は、1つずつのテストでは分からないので、ここで確かめる
class UploadFlowTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  teardown do
    FileUtils.rm_rf(Rails.configuration.x.tmp_upload_root)
    FileUtils.rm_rf(Rails.configuration.x.tmp_audio_root)
  end

  # VP-20 と同じ MP3 128kbps と、WAV。WAV は、テストが遅くならないよう 8kHz・モノラルにする
  {
    "MP3" => [ "251208_0012.MP3", :long_mp3, "original.mp3" ],
    "WAV" => [ "251208_0013.WAV", :long_wav, "original.wav" ]
  }.each do |format, (filename, audio, saved_name)|
    test "#{format} を分けて送ると録音ができ、10分ごとに切り出せて、削除すると何も残らない" do
      data = send(audio)
      # 2回以上に分けて送る大きさであること
      assert_operator data.bytesize, :>, AudioUpload::CHUNK_BYTES
      log_in_as(users(:mahi))

      # 1. 8MB ずつ送る
      post audio_uploads_path, params: { audio_upload: { filename:, byte_size: data.bytesize } }, as: :json
      token = response.parsed_body.fetch("token")
      (0...data.bytesize).step(AudioUpload::CHUNK_BYTES) do |offset|
        put audio_upload_path(token, offset:), params: data.byteslice(offset, AudioUpload::CHUNK_BYTES), headers: { "Content-Type" => "application/octet-stream" }
        assert_response :ok
      end

      # 2. 録音を作る
      post recordings_path, params: { recording: { title: "通しテスト" }, upload_token: token }
      recording = users(:mahi).recordings.for_list.first
      assert_redirected_to recording_path(recording)
      assert_in_delta 610, recording.duration_seconds, 0.2
      assert_equal [ saved_name ], files(recording)

      # 3. 録音を作ったときに入ったジョブが、チャンクを作る
      perform_enqueued_jobs(only: TranscribeRecordingJob)
      assert recording.reload.transcribing?
      assert_enqueued_jobs 1, only: TranscribeChunkJob

      # 4. 1つずつ切り出す。はじめの10分は無音で、そのあとの10秒だけ音が鳴る
      results = recording.transcription_chunks.map do |chunk|
        AudioSplitter.extract(chunk) { |path| [ AudioProbe.duration(path), peak(path) ] }
      end
      assert_equal 2, results.size
      (silent_seconds, silent_peak), (loud_seconds, loud_peak) = results
      assert_in_delta 600, silent_seconds, 0.2
      assert_in_delta 10, loud_seconds, 0.2
      assert_operator silent_peak, :<, 100
      assert_operator loud_peak, :>, 1_000

      # 5. 切り出したものは残らず、録音を削除すると元の音声も消える
      assert_equal [ saved_name ], files(recording)
      recording.destroy!
      assert_not recording.tmp_audio_dir.exist?
      assert_empty TranscriptionChunk.where(recording_id: recording.id)
    end
  end

  private

  # どちらも、10分の無音のあとに、10秒の音が続く音声
  def long_wav
    make_audio("sine=d=10", "-af", "adelay=600000", "-ar", "8000", "-ac", "1", "-f", "wav")
  end

  # 10分ぶんを変換すると時間がかかるので、1秒の音声をつなげる（128kbps は1秒16,000バイト）
  def long_mp3
    [ [ "anullsrc=r=44100:d=1", 600 ], [ "sine=r=44100:d=1", 10 ] ].map do |source, seconds|
      second = make_audio(source, "-ac", "2", "-b:a", "128k", "-write_xing", "0", "-id3v2_version", "0", "-f", "mp3")
      (second * seconds).byteslice(0, seconds * 16_000)
    end.join
  end

  def make_audio(source, *options)
    output, status = Open3.capture2("ffmpeg", "-nostdin", "-v", "error", "-f", "lavfi", "-i", source, *options, "-", binmode: true)
    assert status.success?, "テスト用の音声を作れません"
    output
  end

  def files(recording)
    recording.tmp_audio_dir.children.map { |path| path.basename.to_s }
  end
end
