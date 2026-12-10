require "test_helper"

class BooksControllerTest < ActionDispatch::IntegrationTest
  test "index lists kept books ordered by serial number" do
    get books_url, as: :json

    assert_response :ok
    assert_equal %w[000001 000002], response.parsed_body.pluck("serial_number")
    assert_equal({ "serial_number" => "000001", "title" => "Dune", "author" => "Frank Herbert" },
      response.parsed_body.first.slice("serial_number", "title", "author"))
  end

  test "create adds a book" do
    assert_difference "Book.count", 1 do
      post books_url, params: { serial_number: "000004", title: "Ulysses", author: "James Joyce" }, as: :json
    end

    assert_response :created
    assert_equal "000004", response.parsed_body["serial_number"]
    assert_equal "Ulysses", response.parsed_body["title"]
  end

  test "create strips spaces around title and author" do
    post books_url, params: { serial_number: "000004", title: " Ulysses  ", author: "  James Joyce " }, as: :json

    assert_response :created
    assert_equal [ "Ulysses", "James Joyce" ], response.parsed_body.values_at("title", "author")
  end

  test "create accepts a six-digit serial number sent as a JSON number" do
    post books_url, params: { serial_number: 123456, title: "Ulysses", author: "James Joyce" }, as: :json

    assert_response :created
    assert_equal "123456", response.parsed_body["serial_number"]
  end

  test "create rejects a five-digit serial number sent as a JSON number" do
    post books_url, params: { serial_number: 12345, title: "Ulysses", author: "James Joyce" }, as: :json

    assert_response :unprocessable_content
    assert response.parsed_body.dig("errors", "serial_number").present?
  end

  test "create rejects the serial number of a deleted book" do
    post books_url, params: { serial_number: "000003", title: "Again", author: "Someone" }, as: :json

    assert_response :unprocessable_content
    assert_equal [ "has already been taken" ], response.parsed_body.dig("errors", "serial_number")
  end

  test "create without book fields is a bad request" do
    post books_url, params: {}, as: :json

    assert_response :bad_request
  end

  test "show returns a book" do
    get book_url("000001"), as: :json

    assert_response :ok
    assert_equal "Dune", response.parsed_body["title"]
  end

  test "show hides a deleted book" do
    get book_url("000003"), as: :json

    assert_response :not_found
    assert_equal "Book not found", response.parsed_body["error"]
  end

  test "show answers not found for an unknown serial number" do
    get book_url("999999"), as: :json

    assert_response :not_found
  end

  test "destroy soft-deletes a book" do
    delete book_url("000001"), as: :json

    assert_response :no_content
    assert books(:dune).reload.deleted_at

    get book_url("000001"), as: :json
    assert_response :not_found
  end

  test "destroy refuses a borrowed book" do
    delete book_url("000002"), as: :json

    assert_response :conflict
    assert_equal "Book is borrowed", response.parsed_body["error"]
    assert_nil books(:emma).reload.deleted_at
  end

  test "index shows status and current borrowing" do
    get books_url, as: :json

    dune, emma = response.parsed_body
    assert_equal "available", dune["status"]
    assert dune.key?("current_borrowing")
    assert_nil dune["current_borrowing"]
    assert_equal "borrowed", emma["status"]
    assert_equal "100002", emma.dig("current_borrowing", "reader", "card_number")
    assert_equal borrowings(:emma_by_bob).due_on.iso8601, emma.dig("current_borrowing", "due_on")
    assert_equal false, emma.dig("current_borrowing", "overdue")
  end

  test "index flags an overdue borrowing" do
    travel_to borrowings(:emma_by_bob).due_on + 1 do
      get books_url, as: :json
    end

    assert_equal true, response.parsed_body.second.dig("current_borrowing", "overdue")
  end

  test "show lists borrowing history newest first with reader data" do
    books(:dune).borrow!(readers(:bob))

    get book_url("000001"), as: :json

    body = response.parsed_body
    assert_equal "borrowed", body["status"]
    assert_equal %w[100002 100001], body["borrowings"].map { it.dig("reader", "card_number") }
    returned = body["borrowings"].second
    assert_equal borrowings(:dune_returned).returned_at.utc.iso8601(3), returned["returned_at"]
    assert_equal "Ann Reader", returned.dig("reader", "name")
  end

  test "index queries do not grow with the number of borrowed books" do
    baseline = count_queries { get books_url, as: :json }
    2.times { |i| Book.create!(serial_number: "00010#{i}", title: "T", author: "A").borrow!(readers(:ann)) }

    assert_equal baseline, count_queries { get books_url, as: :json }
  end

  test "show queries do not grow with the borrowing history" do
    baseline = count_queries { get book_url("000001"), as: :json }
    2.times { books(:dune).borrow!(readers(:bob)) && books(:dune).return! }

    assert_equal baseline, count_queries { get book_url("000001"), as: :json }
  end

  test "index pages books fifty at a time" do
    Book.insert_all(51.times.map { |i| { serial_number: format("%06d", 100 + i), title: "T", author: "A" } })

    get books_url, as: :json
    assert_equal 50, response.parsed_body.size
    assert_equal "000001", response.parsed_body.first["serial_number"]

    get books_url(page: 2), as: :json
    assert_equal %w[000148 000149 000150], response.parsed_body.pluck("serial_number")
  end

  test "index treats an invalid page as the first" do
    get books_url(page: "abc"), as: :json
    assert_equal %w[000001 000002], response.parsed_body.pluck("serial_number")

    get books_url(page: 0), as: :json
    assert_equal %w[000001 000002], response.parsed_body.pluck("serial_number")
  end

  test "index answers a page beyond the integer range with an empty list" do
    get books_url(page: "99999999999999999999"), as: :json

    assert_response :ok
    assert_equal [], response.parsed_body
  end

  test "show pages the borrowing history fifty at a time" do
    Borrowing.insert_all(51.times.map { |i| { book_id: books(:dune).id, reader_id: readers(:bob).id, borrowed_at: (100 + i).days.ago, due_on: Date.current, returned_at: Time.current } })

    get book_url("000001"), as: :json
    assert_equal 50, response.parsed_body["borrowings"].size

    get book_url("000001", page: 2), as: :json
    assert_equal "Dune", response.parsed_body["title"]
    assert_equal 2, response.parsed_body["borrowings"].size
  end

  private
    def count_queries(&block)
      count = 0
      counter = ->(*, payload) { count += 1 unless payload[:name].in?(%w[SCHEMA TRANSACTION]) }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
      count
    end
end
