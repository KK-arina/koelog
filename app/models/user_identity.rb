class UserIdentity < ApplicationRecord
  # omniauth のストラテジー名（Google は #32、LINE は #33）
  PROVIDERS = %w[google_oauth2 line_v2_1].freeze

  belongs_to :user

  validates :provider, presence: true, inclusion: { in: PROVIDERS }
  # 1人につき各サービス1つまで（DB の UNIQUE (user_id, provider) と同じ）
  validates :provider, uniqueness: { scope: :user_id }
  # 同じ Google / LINE アカウントを2人に紐付けない（DB の UNIQUE (provider, uid) と同じ）
  validates :uid, presence: true, length: { maximum: 255 }, uniqueness: { scope: :provider }
end
