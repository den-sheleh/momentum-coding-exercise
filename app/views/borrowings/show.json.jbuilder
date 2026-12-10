json.partial! "borrowings/borrowing", borrowing: @borrowing
json.book do
  json.partial! "books/book", book: @book
end
