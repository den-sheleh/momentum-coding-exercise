# Idempotent demo data: safe to run more than once.

books = [
  [ "000001", "Dune", "Frank Herbert" ],
  [ "000002", "Emma", "Jane Austen" ],
  [ "000003", "Ulysses", "James Joyce" ],
  [ "000004", "Moby-Dick", "Herman Melville" ],
  [ "000005", "The Hobbit", "J. R. R. Tolkien" ],
  [ "000006", "An Old Atlas", "Unknown" ]
].to_h { |serial_number, title, author| [ serial_number, Book.find_or_create_by!(serial_number:) { it.assign_attributes(title:, author:) } ] }

ann, bob, = [
  [ "100001", "Ann Reader", "ann@example.com" ],
  [ "100002", "Bob Reader", "bob@example.com" ],
  [ "100003", "Cid Reader", "cid@example.com" ]
].map { |card_number, name, email| Reader.find_or_create_by!(card_number:) { it.assign_attributes(name:, email:) } }

books["000006"].update!(deleted_at: 1.week.ago) unless books["000006"].deleted_at

# Borrowed 28 days ago: due in two days, so the reminder job has mail to send.
books["000002"].borrowings.find_or_create_by!(reader: bob, returned_at: nil) do |borrowing|
  borrowing.borrowed_at = 28.days.ago
  borrowing.due_on = borrowing.borrowed_at.to_date + Borrowing::LOAN_PERIOD
end

books["000001"].borrowings.where.not(returned_at: nil).find_or_create_by!(reader: ann) do |borrowing|
  borrowing.borrowed_at = 60.days.ago
  borrowing.due_on = borrowing.borrowed_at.to_date + Borrowing::LOAN_PERIOD
  borrowing.returned_at = 45.days.ago
end
