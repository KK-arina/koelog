# This configuration file will be evaluated by Puma. The top-level methods that
# are invoked here are part of Puma's configuration DSL. For more information
# about methods provided by the DSL, see https://puma.io/puma/Puma/DSL.html.
#
# Puma starts a configurable number of processes (workers) and each process
# serves each request in a thread from an internal thread pool.
#
# You can control the number of workers using ENV["WEB_CONCURRENCY"]. You
# should only set this value when you want to run 2 or more workers. The
# default is already 1. You can set it to `auto` to automatically start a worker
# for each available processor.
#
# The ideal number of threads per worker depends both on how much time the
# application spends waiting for IO operations and on how much you wish to
# prioritize throughput over latency.
#
# As a rule of thumb, increasing the number of threads will increase how much
# traffic a given process can handle (throughput), but due to CRuby's
# Global VM Lock (GVL) it has diminishing returns and will degrade the
# response time (latency) of the application.
#
# The default is set to 3 threads as it's deemed a decent compromise between
# throughput and latency for the average Rails application.
#
# Any libraries that use a connection pool or another resource pool should
# be configured to provide at least as many connections as the number of
# threads. This includes Active Record's `pool` parameter in `database.yml`.
threads_count = ENV.fetch("RAILS_MAX_THREADS", 3)
threads threads_count, threads_count

# Specifies the `port` that Puma will listen on to receive requests; default is 3000.
port ENV.fetch("PORT", 3000)

# 1回のリクエストの大きさの上限（#14）。超えたら、本文を受け取らずに 413 で断る。
# 音声は 8MB ずつ分けて送ってくる（AudioUpload::CHUNK_BYTES）ので、10MB あれば足りる
http_content_length_limit 10 * 1024 * 1024

# Allow puma to be restarted by `bin/rails restart` command.
plugin :tmp_restart

# Specify the PID file. Defaults to tmp/pids/server.pid in development.
# In other environments, only set the PID file if requested.
pidfile ENV["PIDFILE"] if ENV["PIDFILE"]

# GoodJob を Puma の中で動かす（async）ための停止と再起動（#10）
# スレッドは fork で引き継がれないので、Worker を作る前に止め、Worker の中で動かし直す
# 親プロセスでジョブが動き続けるのを防ぐ意味もある
if ENV.fetch("WEB_CONCURRENCY", 0).to_i > 0
  before_fork { GoodJob.shutdown }
  before_worker_boot { GoodJob.restart }
  before_worker_shutdown { GoodJob.shutdown }
end

# 終わるときに、動いているジョブを待ってから止める
# at_exit は fork した Worker にも引き継がれるので、親プロセスだけで動くようにする
main_pid = Process.pid
at_exit { GoodJob.shutdown if Process.pid == main_pid }
