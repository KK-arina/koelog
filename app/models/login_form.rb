# ログイン画面のフォーム（#7）。DB には保存しない。
# shared/_form_field が form.object（errors・human_attribute_name）を使うので、ActiveModel で形だけ用意する
class LoginForm
  include ActiveModel::Model
  include ActiveModel::Attributes

  attribute :email, :string
  attribute :password, :string

  # メールとパスワードが合えば User、合わなければ nil を返す。
  # authenticate_by は、メールが存在しないときも bcrypt の計算をするので、応答時間でメールの有無が分からない。
  # メールは User の normalizes で小文字・前後の空白なしにしてから探す
  def authenticate
    User.authenticate_by(email: email, password: password)
  end
end
