json.extract! borrowing, :borrowed_at, :due_on, :returned_at
json.overdue borrowing.overdue?
json.reader do
  json.partial! "readers/reader", reader: borrowing.reader
end
