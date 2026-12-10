require "test_helper"

class ReaderTest < ActiveSupport::TestCase
  def build(**attributes)
    Reader.new({ card_number: "100003", name: "Cid", email: "cid@example.com" }.merge(attributes))
  end

  test "fixture is valid" do
    assert readers(:ann).valid?
  end

  test "card number must be exactly six digits" do
    %w[12345 1234567 12a456].each do |card_number|
      assert_not build(card_number:).valid?, "#{card_number} should be invalid"
    end
  end

  test "card number is unique" do
    reader = build(card_number: readers(:ann).card_number)
    assert_not reader.valid?
    assert_includes reader.errors[:card_number], "has already been taken"
  end

  test "email is stripped and downcased" do
    assert_equal "ann@example.com", Reader.new(email: " Ann@Example.COM ").email
  end

  test "email is unique regardless of case" do
    reader = build(email: "ANN@example.com")
    assert_not reader.valid?
    assert_includes reader.errors[:email], "has already been taken"
  end

  test "name and email are required" do
    assert_not build(name: "").valid?
    assert_not build(email: "").valid?
  end

  test "email must look like an address" do
    assert_not build(email: "ann").valid?
  end

  test "database rejects a malformed card number" do
    assert_raises(ActiveRecord::StatementInvalid) { build(card_number: "12345").save(validate: false) }
  end
end
