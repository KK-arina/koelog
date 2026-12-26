module RecordingsHelper
  # 状態バッジの色（モックアップの .st-gray などと同じ）
  RECORDING_STATUS_COLORS = {
    "uploaded" => "bg-slate-200 text-slate-700",
    "splitting" => "bg-amber-100 text-amber-800",
    "transcribing" => "bg-blue-100 text-blue-800",
    "completed" => "bg-green-100 text-green-800",
    "failed" => "bg-red-100 text-red-800"
  }.freeze

  # 状態バッジ。文字起こし中は「文字起こし中 4/10」。スマホは幅が狭いので「4/10」だけを見せる（読み上げでは全部読む）
  def recording_status_badge(recording)
    label = I18n.t(recording.status, scope: "recordings.statuses")
    if recording.transcribing? && recording.chunks_count.positive?
      count = "#{recording.completed_chunks_count}/#{recording.chunks_count}"
      label = safe_join([ tag.span(label, class: "sr-only md:not-sr-only"), " ", count ])
    end

    tag.span(label, class: "rounded-full px-2.5 py-0.5 text-[11px] font-bold whitespace-nowrap #{RECORDING_STATUS_COLORS.fetch(recording.status)}")
  end

  # 録音の長さ：1時間32分・1時間05分・42分・30秒（端数は切り捨て）。まだ分からなければ nil
  def recording_duration(seconds)
    return if seconds.nil?

    total = seconds.to_i
    return "#{total}秒" if total < 60

    hours, minutes = (total / 60).divmod(60)
    hours.zero? ? "#{minutes}分" : format("%d時間%02d分", hours, minutes)
  end
end
