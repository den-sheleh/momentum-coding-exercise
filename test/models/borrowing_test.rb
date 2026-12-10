require "test_helper"

class BorrowingTest < ActiveSupport::TestCase
  setup { travel_to Time.utc(2027, 1, 10, 10) }

  def borrowing_due(due_on, **attributes)
    book = Book.create!(serial_number: format("%06d", 100 + Book.count), title: "T", author: "A")
    Borrowing.create!(book:, reader: readers(:ann), borrowed_at: due_on - 30, due_on:, **attributes)
  end

  test "overdue only after the due date while active" do
    borrowing = borrowing_due(Date.current)
    assert_not borrowing.overdue?
    assert borrowing.overdue?(Date.current + 1)

    borrowing.update!(returned_at: Time.current)
    assert_not borrowing.overdue?(Date.current + 1)
  end

  test "returned? reflects returned_at" do
    assert borrowings(:dune_returned).returned?
    assert_not borrowings(:emma_by_bob).returned?
  end

  test "active excludes returned borrowings" do
    assert_includes Borrowing.active, borrowings(:emma_by_bob)
    assert_not_includes Borrowing.active, borrowings(:dune_returned)
  end

  test "due soon covers the next three days, not today" do
    today = Date.current
    in_four, in_three, in_one, due_today = [ 4, 3, 1, 0 ].map { |days| borrowing_due(today + days) }

    assert_not_includes Borrowing.due_soon(today), in_four
    assert_includes Borrowing.due_soon(today), in_three
    assert_includes Borrowing.due_soon(today), in_one
    assert_not_includes Borrowing.due_soon(today), due_today
  end

  test "due today covers today and missed earlier due dates" do
    today = Date.current
    due_today = borrowing_due(today)
    missed = borrowing_due(today - 2)
    tomorrow = borrowing_due(today + 1)

    assert_includes Borrowing.due_today(today), due_today
    assert_includes Borrowing.due_today(today), missed
    assert_not_includes Borrowing.due_today(today), tomorrow
  end

  test "reminder scopes skip returned or already reminded borrowings" do
    today = Date.current
    returned = borrowing_due(today + 2, returned_at: Time.current)
    reminded_soon = borrowing_due(today + 2, due_soon_reminder_sent_at: Time.current)
    reminded_today = borrowing_due(today, due_today_reminder_sent_at: Time.current)
    returned_today = borrowing_due(today, returned_at: Time.current)

    assert_not_includes Borrowing.due_soon(today), returned
    assert_not_includes Borrowing.due_soon(today), reminded_soon
    assert_not_includes Borrowing.due_today(today), reminded_today
    assert_not_includes Borrowing.due_today(today), returned_today
  end

  test "database allows only one active borrowing per book" do
    assert_raises(ActiveRecord::RecordNotUnique) do
      Borrowing.create!(book: books(:emma), reader: readers(:ann), borrowed_at: Time.current, due_on: Date.current + 30)
    end
  end
end
