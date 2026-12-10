json.partial! "readers/reader", reader: @reader
json.current_borrowings @borrowings do |borrowing|
  json.extract! borrowing, :borrowed_at, :due_on
  json.overdue borrowing.overdue?
  json.book do
    json.extract! borrowing.book, :serial_number, :title, :author
  end
end
