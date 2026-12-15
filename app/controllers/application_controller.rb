class ApplicationController < ActionController::Base
  # ログイン状態の管理と、既定のログイン必須（#7。app/controllers/concerns/authentication.rb）
  include Authentication

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes
end
