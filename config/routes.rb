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

  # 未ログインなら Authentication#require_login でログイン画面へ移る（#7）。
  # ログイン済みなら仮のトップページを表示する（#13 で録音一覧へ移す）
  root "home#index"
end
