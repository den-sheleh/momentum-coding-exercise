require "test_helper"

class BookTest < ActiveSupport::TestCase
  def build(**attributes)
    Book.new({ serial_number: "000004", title: "Ulysses", author: "James Joyce" }.merge(attributes))
  end

  test "serial number keeps leading zeros" do
    assert_equal "000001", books(:dune).reload.serial_number
  end

  test "serial number must be exactly six digits" do
    %w[12345 1234567 12a456].each do |serial_number|
      assert_not build(serial_number:).valid?, "#{serial_number} should be invalid"
    end
  end

  test "title and author are required" do
    assert_not build(title: "").valid?
    assert_not build(author: "").valid?
  end

  test "serial number is unique" do
    assert_not build(serial_number: "000001").valid?
  end

  test "serial number of a deleted book stays taken" do
    book = build(serial_number: books(:gone).serial_number)
    assert_not book.valid?
    assert_includes book.errors[:serial_number], "has already been taken"
  end

  test "kept excludes deleted books" do
    assert_includes Book.kept, books(:dune)
    assert_not_includes Book.kept, books(:gone)
  end

  test "soft delete sets deleted_at and keeps the row" do
    freeze_time do
      books(:dune).soft_delete!
      assert_equal Time.current, books(:dune).reload.deleted_at
    end
    assert Book.exists?(books(:dune).id)
  end

  test "to_param is the serial number" do
    assert_equal "000001", books(:dune).to_param
  end

  test "database rejects a malformed serial number" do
    assert_raises(ActiveRecord::StatementInvalid) { build(serial_number: "12345").save(validate: false) }
  end
end
