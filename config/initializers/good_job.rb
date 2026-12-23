# GoodJob（バックグラウンドのジョブ）の、開発と本番で共通の設定（#10）
# execution_mode は環境ごとに config/environments/ に書く
Rails.application.configure do
  # 1つのプロセス（Puma の Worker）の中で同時に動かすジョブの数
  # この数を変えると、config/database.yml の max_connections も一緒に変わる
  config.good_job.threads = ENV.fetch("GOOD_JOB_THREADS", 2).to_i

  # LISTEN/NOTIFY は接続を1本つなぎっぱなしにするので使わない（Neon の Compute を止めやすくするため）
  config.good_job.enable_listen_notify = false

  # 代わりに、10秒ごとに新しいジョブを探す
  # 開発の既定は「探さない（-1）」なので、書かないと別のプロセスが入れたジョブが動かない
  config.good_job.poll_interval = 10

  # ジョブを取り出す順番。次のメジャー版の動きに合わせる（書かないと非推奨の警告が出る）
  config.good_job.dequeue_query_sort = :scheduled_at
end
