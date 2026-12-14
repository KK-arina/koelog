Rails.application.routes.draw do
  # Render のヘルスチェック用。アプリが起動していれば 200 を返す（DB には触れない）
  get "up" => "rails/health#show", as: :rails_health_check

  # アカウント作成（#6）。送信先も /signup にして、エラーの画面で再読み込みしても 404 にならないようにする
  get "signup" => "users#new", as: :signup
  post "signup" => "users#create"

  # 仮のトップページ（#3）。#7 で、未ログインならログイン画面・ログイン済みなら録音一覧に振り分ける
  root "home#index"
end
