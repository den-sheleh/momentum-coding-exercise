require "test_helper"

class ReadersControllerTest < ActionDispatch::IntegrationTest
  test "index lists readers ordered by card number" do
    get readers_url, as: :json

    assert_response :ok
    assert_equal %w[100001 100002], response.parsed_body.pluck("card_number")
    assert_equal({ "card_number" => "100001", "name" => "Ann Reader", "email" => "ann@example.com" }, response.parsed_body.first)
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
