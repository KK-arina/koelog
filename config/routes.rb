Rails.application.routes.draw do
  # Render のヘルスチェック用。アプリが起動していれば 200 を返す（DB には触れない）
  get "up" => "rails/health#show", as: :rails_health_check

  # アカウント作成（#6）。送信先も /signup にして、エラーの画面で再読み込みしても 404 にならないようにする
  get "signup" => "users#new", as: :signup
  post "signup" => "users#create"

  # ログイン・ログアウト（#7）。送信先も /login にする（理由は /signup と同じ）
  get "login" => "sessions#new", as: :login
  post "login" => "sessions#create"
  delete "logout" => "sessions#destroy", as: :logout

  # 録音（#13〜）。編集・削除などは、画面を作る ISSUE で足す
  resources :recordings, only: %i[index new create show]

  # 音声ファイルの受け取り（#14）。8MB ずつ分けて送ってくるので、録音とは別の入口にする
  resources :audio_uploads, only: %i[create update], param: :token

  # 未ログインならログイン画面へ（Authentication#require_login）、ログイン済みなら録音一覧へ移る（#7・#13）
  root "home#index"
end
