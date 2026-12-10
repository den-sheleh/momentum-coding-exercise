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
end
