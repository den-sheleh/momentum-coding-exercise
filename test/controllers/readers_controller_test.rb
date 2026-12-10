require "test_helper"

class ReadersControllerTest < ActionDispatch::IntegrationTest
  test "index lists readers ordered by card number" do
    get readers_url, as: :json

    assert_response :ok
    assert_equal %w[100001 100002], response.parsed_body.pluck("card_number")
    assert_equal({ "card_number" => "100001", "name" => "Ann Reader", "email" => "ann@example.com" }, response.parsed_body.first)
  end

  test "index pages readers fifty at a time" do
    Reader.insert_all(51.times.map { |i| { card_number: format("%06d", 200000 + i), name: "R", email: "r#{i}@example.com" } })

    get readers_url, as: :json
    assert_equal 50, response.parsed_body.size

    get readers_url(page: 2), as: :json
    assert_equal %w[200048 200049 200050], response.parsed_body.pluck("card_number")
  end

  test "show returns a reader with current borrowings" do
    freeze_time
    books(:dune).borrow!(readers(:bob))
    get reader_url("100002"), as: :json

    assert_response :ok
    body = response.parsed_body
    assert_equal({ "card_number" => "100002", "name" => "Bob Reader", "email" => "bob@example.com" }, body.except("current_borrowings"))
    assert_equal %w[000002 000001], body["current_borrowings"].map { it.dig("book", "serial_number") }
    assert_equal({ "serial_number" => "000001", "title" => "Dune", "author" => "Frank Herbert" }, body["current_borrowings"].last["book"])
    assert_equal (Date.current + 30).iso8601, body["current_borrowings"].last["due_on"]
    assert_equal false, body["current_borrowings"].last["overdue"]
  end

  test "show leaves out returned books and flags overdue ones" do
    borrowings(:emma_by_bob).update!(due_on: Date.yesterday)
    get reader_url("100001"), as: :json
    assert_equal [], response.parsed_body["current_borrowings"]

    get reader_url("100002"), as: :json
    assert_equal true, response.parsed_body["current_borrowings"].first["overdue"]
  end

  test "show with an unknown card number is not found" do
    get reader_url("999999"), as: :json

    assert_response :not_found
    assert_equal "Reader not found", response.parsed_body["error"]
  end

  test "create adds a reader" do
    assert_difference "Reader.count", 1 do
      post readers_url, params: { card_number: "100003", name: "Cid", email: " Cid@Example.com " }, as: :json
    end

    assert_response :created
    assert_equal({ "card_number" => "100003", "name" => "Cid", "email" => "cid@example.com" }, response.parsed_body)
  end

  test "create rejects an invalid card number" do
    post readers_url, params: { card_number: "123", name: "Cid", email: "cid@example.com" }, as: :json

    assert_response :unprocessable_content
    assert response.parsed_body.dig("errors", "card_number").present?
  end

  test "create rejects an email taken in another case" do
    assert_no_difference "Reader.count" do
      post readers_url, params: { card_number: "100003", name: "Cid", email: "ANN@example.com" }, as: :json
    end

    assert_response :unprocessable_content
    assert_equal [ "has already been taken" ], response.parsed_body.dig("errors", "email")
  end

  test "create without reader fields is a bad request" do
    post readers_url, params: {}, as: :json

    assert_response :bad_request
    assert response.parsed_body["error"].present?
  end
end
