# 環境変数 ALLOWED_EMAILS（カンマ区切り）に書いたメールアドレスだけを許可する。
# 自分用のアプリで、Groq の無料枠もアプリ全体で共有のため（docs/er_diagram.md 2-1）。
# 空、または未設定なら、誰も登録できない。
class AllowedEmail
  def self.allowed?(email)
    return false if email.blank?

    list.include?(email.strip.downcase)
  end

  # 呼ぶたびに ENV を読む（テストや Render で値を変えたとき、すぐに反映するため）
  def self.list
    ENV.fetch("ALLOWED_EMAILS", "").split(",").map { |e| e.strip.downcase }.reject(&:empty?)
  end
end
