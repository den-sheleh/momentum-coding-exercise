json.extract! book, :serial_number, :title, :author
json.status book.status
json.current_borrowing do
  if book.current_borrowing
    json.partial! "borrowings/borrowing", borrowing: book.current_borrowing
  else
    json.null!
  end
end
