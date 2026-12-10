require "test_helper"

class SeedsTest < ActiveSupport::TestCase
  test "seeding again does not lend a returned book anew" do
    Rails.application.load_seed
    Book.find_by!(serial_number: "000002").return!

    Rails.application.load_seed

    assert_nil Book.find_by!(serial_number: "000002").current_borrowing
  end
end
