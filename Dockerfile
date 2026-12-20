# syntax=docker/dockerfile:1
# check=error=true

# 本番（Render）用の Dockerfile。開発は Dockerfile.dev を使う
# Render は main に push されるとこのファイルからイメージを作り、下の CMD で起動する
# 手元で試すときは docker build -t koelog-prod-test . でイメージを作る（#4 の確認手順）

# Ruby の版は Dockerfile.dev・.ruby-version・README と必ずそろえる（README「Ruby の版を上げるとき」）
ARG RUBY_VERSION=3.4.13
FROM docker.io/library/ruby:$RUBY_VERSION-slim-trixie AS base

# アプリを置く場所
WORKDIR /rails

# 実行に必要なパッケージ
# ffmpeg：録音の長さの取得（ffprobe）と、音声の変換・切り出しに使う（#15・#16）
# postgresql-client：bin/rails dbconsole などで使う
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y curl ffmpeg libjemalloc2 postgresql-client && \
    ln -s /usr/lib/$(uname -m)-linux-gnu/libjemalloc.so.2 /usr/local/lib/libjemalloc.so && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

# 本番用の環境変数。jemalloc でメモリの断片化を減らす（Render 無料プランはメモリ 512MB のため）
ENV RAILS_ENV="production" \
    BUNDLE_DEPLOYMENT="1" \
    BUNDLE_PATH="/usr/local/bundle" \
    BUNDLE_WITHOUT="development:test" \
    LD_PRELOAD="/usr/local/lib/libjemalloc.so"

# ビルド用の段階（gem のコンパイルに使う道具は、最終のイメージに入れない）
FROM base AS build

# gem のビルドに必要なパッケージ
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y build-essential git libpq-dev libyaml-dev pkg-config && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

# gem を入れる
COPY vendor/* ./vendor/
COPY Gemfile Gemfile.lock ./

# -j 1 は並列コンパイルを止める設定（QEMU の不具合を避けるため: https://github.com/rails/bootsnap/issues/495）
RUN bundle install && \
    rm -rf ~/.bundle/ "${BUNDLE_PATH}"/ruby/*/cache "${BUNDLE_PATH}"/ruby/*/bundler/gems/*/.git && \
    bundle exec bootsnap precompile -j 1 --gemfile

# アプリのコードをコピーする（.env と config/master.key は .dockerignore で除いている）
COPY . .

# 起動を速くするため、アプリのコードを事前にコンパイルする
RUN bundle exec bootsnap precompile -j 1 app/ lib/

# CSS などのアセットを作る。RAILS_MASTER_KEY なしで作れるよう、ダミーの secret_key_base を使う
RUN SECRET_KEY_BASE_DUMMY=1 ./bin/rails assets:precompile

# 最終のイメージ
FROM base

# 安全のため、root ではないユーザー（rails）で動かす
RUN groupadd --system --gid 1000 rails && \
    useradd rails --uid 1000 --gid 1000 --create-home --shell /bin/bash
USER 1000:1000

# ビルドした gem とアプリをコピーする
COPY --chown=rails:rails --from=build "${BUNDLE_PATH}" "${BUNDLE_PATH}"
COPY --chown=rails:rails --from=build /rails /rails

# 起動の前に server.pid の削除と db:migrate を行う（bin/docker-entrypoint）
ENTRYPOINT ["/rails/bin/docker-entrypoint"]

# Puma を直接起動する。Puma は config/puma.rb の port ENV.fetch("PORT", 3000) で待ち受け、
# Render が渡す PORT=10000 を使う
# Thruster は使わない（Render の入口が HTTPS と HTTP/2 を受け持ち、Thruster の読み込み
# タイムアウト〔既定30秒〕では 600MB のアップロード〔#14〕が終わらないため）
EXPOSE 10000
CMD ["./bin/rails", "server"]
