require "test_helper"

class AllowedEmailTest < ActiveSupport::TestCase
  test "カンマ区切りで、前後の空白と大文字・小文字の違いを無視する" do
    with_allowed_emails(" Mahi@Example.com , second@example.com,") do
      assert_equal [ "mahi@example.com", "second@example.com" ], AllowedEmail.list
      assert AllowedEmail.allowed?("mahi@example.com")
      assert AllowedEmail.allowed?("  SECOND@example.COM ")
      assert_not AllowedEmail.allowed?("third@example.com")
    end
  end

  test "空・未設定なら誰も許可しない" do
    [ "", nil ].each do |value|
      with_allowed_emails(value) do
        assert_empty AllowedEmail.list
        assert_not AllowedEmail.allowed?("mahi@example.com")
      end
    end
  end

  test "空のメールは許可しない" do
    with_allowed_emails("mahi@example.com") do
      assert_not AllowedEmail.allowed?(nil)
      assert_not AllowedEmail.allowed?("  ")
    end
  end
end
