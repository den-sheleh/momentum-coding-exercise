require "test_helper"

class BorrowingsControllerTest < ActionDispatch::IntegrationTest
  test "create borrows a book for 30 days" do
    travel_to Time.utc(2027, 1, 1, 10) do
      post book_borrowing_url("000001"), params: { card_number: "100001" }, as: :json
    end

    assert_response :created
    body = response.parsed_body
    assert_equal "2027-01-01T10:00:00.000Z", body["borrowed_at"]
    assert_equal "2027-01-31", body["due_on"]
    assert_nil body["returned_at"]
    assert_equal false, body["overdue"]
    assert_equal "100001", body.dig("reader", "card_number")
    assert_equal({ "serial_number" => "000001", "title" => "Dune", "author" => "Frank Herbert" }, body["book"])
  end

  test "create on a borrowed book is a conflict" do
    post book_borrowing_url("000002"), params: { card_number: "100001" }, as: :json

    assert_response :conflict
    assert_equal "Book is already borrowed", response.parsed_body["error"]
  end

  test "create beyond the reader's limit is a conflict" do
    5.times { |i| Book.create!(serial_number: "00020#{i}", title: "T", author: "A").borrow!(readers(:ann)) }

    post book_borrowing_url("000001"), params: { card_number: "100001" }, as: :json

    assert_response :conflict
    assert_equal "Reader already has 5 books", response.parsed_body["error"]
  end

  test "create for a reader with an overdue book is a conflict" do
    Borrowing.create!(book: Book.create!(serial_number: "000200", title: "T", author: "A"), reader: readers(:ann), borrowed_at: 31.days.ago, due_on: Date.yesterday)

    post book_borrowing_url("000001"), params: { card_number: "100001" }, as: :json

    assert_response :conflict
    assert_equal "Reader has overdue books", response.parsed_body["error"]
  end

  test "create with an unknown card number is not found" do
    post book_borrowing_url("000001"), params: { card_number: "999999" }, as: :json

    assert_response :not_found
    assert_equal "Reader not found", response.parsed_body["error"]
  end

  test "create on a deleted book is not found" do
    post book_borrowing_url("000003"), params: { card_number: "100001" }, as: :json

    assert_response :not_found
  end

  test "create without a card number is a bad request" do
    post book_borrowing_url("000001"), params: {}, as: :json

    assert_response :bad_request
    assert response.parsed_body["error"].present?
  end

  test "destroy returns a book" do
    freeze_time do
      delete book_borrowing_url("000002"), as: :json

      assert_response :ok
      assert_equal Time.current.utc.iso8601(3), response.parsed_body["returned_at"]
      assert_equal "available", books(:emma).reload.status
    end
  end

  test "destroy on an available book is a conflict" do
    delete book_borrowing_url("000001"), as: :json

    assert_response :conflict
    assert_equal "Book is not borrowed", response.parsed_body["error"]
  end

  test "destroy on a deleted book is not found" do
    delete book_borrowing_url("000003"), as: :json

    assert_response :not_found
  end
end
