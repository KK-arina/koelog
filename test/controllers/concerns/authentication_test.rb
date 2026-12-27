require "test_helper"

# Authentication（#7）の require_login と、ログイン後に戻るページ。
# どの画面の作りにも左右されないよう、テストの中だけのコントローラーとルートで確かめる
class AuthenticationTest < ActionDispatch::IntegrationTest
  class SecretsController < ApplicationController
    def show
      render plain: "secret"
    end

    def create
      render plain: "created"
    end
  end

  # ログイン画面とヘッダーが使うルートも一緒に作る（with_routing の中では、アプリのルートが置き換わるため）
  def with_secret_routes
    with_routing do |set|
      set.draw do
        get "login" => "sessions#new", as: :login
        post "login" => "sessions#create"
        delete "logout" => "sessions#destroy", as: :logout
        get "signup" => "users#new", as: :signup
        get "secret" => "authentication_test/secrets#show"
        post "secret" => "authentication_test/secrets#create"
        get "recordings" => "recordings#index", as: :recordings
        get "recordings/new" => "recordings#new", as: :new_recording
        get "recordings/:id" => "recordings#show", as: :recording
        root "home#index"
      end
      yield
    end
  end

  test "未ログインで GET すると、開こうとしたページを redirect_to に付けてログイン画面へ移る" do
    with_secret_routes do
      get "/secret?page=2"

      assert_redirected_to login_path(redirect_to: "/secret?page=2")
    end
  end

  test "未ログインで POST すると、redirect_to を付けずにログイン画面へ移る" do
    with_secret_routes do
      post "/secret"

      assert_redirected_to login_path
    end
  end

  test "HEAD は GET と同じルートを通るので、GET と同じく redirect_to を付ける" do
    with_secret_routes do
      head "/secret?page=2"

      assert_redirected_to login_path(redirect_to: "/secret?page=2")
    end
  end

  test "ログイン画面を通ると、開こうとしたページに戻る" do
    with_secret_routes do
      get "/secret?page=2"
      follow_redirect!
      return_to = css_select("input[type=hidden][name=redirect_to]").first["value"]
      assert_equal "/secret?page=2", return_to

      post login_path, params: { session: { email: "mahi@example.com", password: FIXTURE_PASSWORD }, redirect_to: return_to }
      assert_redirected_to "/secret?page=2"

      follow_redirect!
      assert_response :success
      assert_equal "secret", response.body
    end
  end

  test "削除されたアカウントのセッションは、未ログインとして扱う" do
    with_secret_routes do
      log_in_as(users(:mahi))
      users(:mahi).destroy!

      get "/secret"
      assert_redirected_to login_path(redirect_to: "/secret")
    end
  end

  test "ヘルスチェック（/up）は、ログインしていなくても 200 を返す" do
    get rails_health_check_path

    assert_response :success
  end
end
