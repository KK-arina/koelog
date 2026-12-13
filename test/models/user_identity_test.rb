require "test_helper"

class UserIdentityTest < ActiveSupport::TestCase
  test "フィクスチャは有効" do
    assert user_identities(:mahi_google).valid?
  end

  test "provider は google_oauth2 と line_v2_1 だけ" do
    identity = UserIdentity.new(user: users(:google_only), provider: "github", uid: "1")
    assert_not identity.valid?
    assert identity.errors.of_kind?(:provider, :inclusion)

    identity = UserIdentity.new(user: users(:google_only), provider: "line_v2_1", uid: "U2")
    assert identity.valid?
  end

  test "uid は必須" do
    identity = UserIdentity.new(user: users(:google_only), provider: "line_v2_1", uid: "")
    assert_not identity.valid?
    assert identity.errors.of_kind?(:uid, :blank)
  end

  test "同じ Google アカウントを2人に紐付けられない" do
    identity = UserIdentity.new(user: users(:google_only), provider: "google_oauth2", uid: user_identities(:mahi_google).uid)
    assert_not identity.valid?
    assert identity.errors.of_kind?(:uid, :taken)
  end

  test "1人につき各サービス1つまで" do
    identity = UserIdentity.new(user: users(:mahi), provider: "google_oauth2", uid: "999")
    assert_not identity.valid?
    assert identity.errors.of_kind?(:provider, :taken)
  end

  test "同じ uid でもサービスが違えば紐付けられる" do
    identity = UserIdentity.new(user: users(:google_only), provider: "line_v2_1", uid: user_identities(:mahi_google).uid)
    assert identity.valid?
  end

  test "DB の UNIQUE (user_id, provider) も働く（検証を通さない保存でも止まる）" do
    identity = UserIdentity.new(user: users(:mahi), provider: "google_oauth2", uid: "999")
    assert_raises(ActiveRecord::RecordNotUnique) { identity.save(validate: false) }
  end
end
