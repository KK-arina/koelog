class User < ApplicationRecord
  PASSWORD_MIN_LENGTH = 8
  # bcrypt が扱えるのは 72 バイトまで。validations: false で Rails の検証を止めたため、自分で調べる
  PASSWORD_MAX_BYTES = ActiveModel::SecurePassword::MAX_PASSWORD_LENGTH_ALLOWED

  # validations: false … 必須の条件を context で分けるため、検証は下に自分で書く
  # reset_token: false … パスワード再設定は作らないため、再設定のトークンの機能を付けない
  has_secure_password validations: false, reset_token: false

  has_many :user_identities, dependent: :delete_all
  # 1件ずつ destroy する（delete_all では、録音の一時音声を消す処理が動かないため）
  has_many :recordings, dependent: :destroy

  # 保存するときと find_by(email:) で探すときの両方で小文字にする
  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :name, presence: true, length: { maximum: 50 }
  validates :email, presence: true, length: { maximum: 255 },
                    format: { with: URI::MailTo::EMAIL_REGEXP }, uniqueness: true
  # 作るときとメールを変えるときだけ調べる（あとで許可リストから外しても、名前などの変更は失敗させない）
  validate :email_must_be_allowed, if: :will_save_change_to_email?

  # 必須は /signup（#6）と、パスワードの変更・設定（#34）だけ。
  # Google で作るとき（#32）は context を付けずに保存するので、パスワードなしで作れる。
  # on: :create は使わない（save(context: :signup) では :create の検証が動かないため）
  validates :password, presence: true, on: %i[signup password_change]
  # 長さ・72バイト・確認用との一致は、パスワードを入れたとき（作成時と変更時）だけ調べる
  validates :password, length: { minimum: PASSWORD_MIN_LENGTH }, allow_blank: true
  validates :password, confirmation: true, allow_nil: true
  validate :password_within_bcrypt_limit

  # パスワードの有無＋連携の数。#34 で「最後のログイン手段は解除させない」に使う
  def login_methods_count
    (password_digest.present? ? 1 : 0) + user_identities.size
  end

  private

  def email_must_be_allowed
    return if email.blank?

    errors.add(:email, :not_allowed) unless AllowedEmail.allowed?(email)
  end

  def password_within_bcrypt_limit
    return if password.nil?

    errors.add(:password, :password_too_long) if password.bytesize > PASSWORD_MAX_BYTES
  end
end
