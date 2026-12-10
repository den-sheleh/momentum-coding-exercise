require "test_helper"

class BookTest < ActiveSupport::TestCase
  def build(**attributes)
    Book.new({ serial_number: "000004", title: "Ulysses", author: "James Joyce" }.merge(attributes))
  end

  test "serial number keeps leading zeros" do
    assert_equal "000001", books(:dune).reload.serial_number
  end

  test "serial number must be exactly six digits" do
    %w[12345 1234567 12a456].each do |serial_number|
      assert_not build(serial_number:).valid?, "#{serial_number} should be invalid"
    end
  end

  test "title and author are stripped of surrounding spaces" do
    book = build(title: "  Ulysses ", author: " James Joyce  ")

    assert_equal "Ulysses", book.title
    assert_equal "James Joyce", book.author
  end

  test "title and author are required" do
    assert_not build(title: "").valid?
    assert_not build(author: "").valid?
  end

  test "serial number is unique" do
    assert_not build(serial_number: "000001").valid?
  end

  test "serial number of a deleted book stays taken" do
    book = build(serial_number: books(:gone).serial_number)
    assert_not book.valid?
    assert_includes book.errors[:serial_number], "has already been taken"
  end

  test "kept excludes deleted books" do
    assert_includes Book.kept, books(:dune)
    assert_not_includes Book.kept, books(:gone)
  end

  test "soft delete sets deleted_at and keeps the row" do
    freeze_time do
      books(:dune).soft_delete!
      assert_equal Time.current, books(:dune).reload.deleted_at
    end
    assert Book.exists?(books(:dune).id)
  end

  test "to_param is the serial number" do
    assert_equal "000001", books(:dune).to_param
  end

  test "database rejects a malformed serial number" do
    assert_raises(ActiveRecord::StatementInvalid) { build(serial_number: "12345").save(validate: false) }
  end
end

class BookBorrowingTest < ActiveSupport::TestCase
  test "borrow creates a 30-day borrowing" do
    travel_to Time.utc(2027, 1, 1, 10) do
      borrowing = books(:dune).borrow!(readers(:ann))

      assert borrowing.persisted?
      assert_equal readers(:ann), borrowing.reader
      assert_equal Time.current, borrowing.borrowed_at
      assert_equal Date.new(2027, 1, 31), borrowing.due_on
      assert_equal "borrowed", books(:dune).status
    end
  end

  test "borrowing a borrowed book is a conflict" do
    error = assert_raises(ConflictError) { books(:emma).borrow!(readers(:ann)) }
    assert_equal "Book is already borrowed", error.message
  end

  test "borrow sees a borrowing created after the book was loaded" do
    stale = Book.find(books(:dune).id)
    assert_nil stale.current_borrowing
    Borrowing.create!(book: books(:dune), reader: readers(:bob), borrowed_at: Time.current, due_on: Date.current + 30)

    assert_raises(ConflictError) { stale.borrow!(readers(:ann)) }
  end

  test "a reader may hold at most five books" do
    reader = readers(:ann)
    5.times { |i| Book.create!(serial_number: "00020#{i}", title: "T", author: "A").borrow!(reader) }

    error = assert_raises(ConflictError) { books(:dune).borrow!(reader) }
    assert_equal "Reader already has 5 books", error.message
    assert_equal "available", books(:dune).reload.status
  end

  test "a returned book does not count toward the limit" do
    reader = readers(:ann)
    books = 5.times.map { |i| Book.create!(serial_number: "00020#{i}", title: "T", author: "A").tap { it.borrow!(reader) } }
    books.first.return!

    assert books(:dune).borrow!(reader).persisted?
  end

  test "a reader with an overdue book cannot borrow" do
    travel_to Time.utc(2027, 1, 1, 10) do
      Borrowing.create!(book: Book.create!(serial_number: "000200", title: "T", author: "A"), reader: readers(:ann), borrowed_at: 31.days.ago, due_on: Date.yesterday)

      error = assert_raises(ConflictError) { books(:dune).borrow!(readers(:ann)) }
      assert_equal "Reader has overdue books", error.message
      assert_equal "available", books(:dune).reload.status
    end
  end

  test "a book due today does not block borrowing" do
    travel_to Time.utc(2027, 1, 1, 10) do
      Borrowing.create!(book: Book.create!(serial_number: "000200", title: "T", author: "A"), reader: readers(:ann), borrowed_at: 30.days.ago, due_on: Date.current)

      assert books(:dune).borrow!(readers(:ann)).persisted?
    end
  end

  test "borrowing a book deleted meanwhile is not found" do
    stale = Book.kept.find(books(:dune).id)
    Book.find(books(:dune).id).soft_delete!

    assert_raises(ActiveRecord::RecordNotFound) { stale.borrow!(readers(:ann)) }
    assert_nil books(:dune).reload.current_borrowing
  end

  test "deleting a book borrowed meanwhile is a conflict" do
    stale = Book.find(books(:dune).id)
    assert_nil stale.current_borrowing
    Book.find(books(:dune).id).borrow!(readers(:ann))

    assert_raises(ConflictError) { stale.soft_delete! }
    assert_nil books(:dune).reload.deleted_at
  end

  test "return ends the borrowing" do
    freeze_time do
      borrowing = books(:emma).return!

      assert_equal Time.current, borrowing.reload.returned_at
      assert_equal "available", books(:emma).reload.status
    end
  end

  test "returning a book returned meanwhile is a conflict" do
    stale = Book.find(books(:emma).id)
    assert stale.current_borrowing
    returned_at = Book.find(books(:emma).id).return!.returned_at

    assert_raises(ConflictError) { stale.return! }
    assert_equal returned_at, borrowings(:emma_by_bob).reload.returned_at
  end

  test "returning an available book is a conflict" do
    error = assert_raises(ConflictError) { books(:dune).return! }
    assert_equal "Book is not borrowed", error.message
  end

  test "status reflects the current borrowing" do
    assert_equal "available", books(:dune).status
    assert_equal "borrowed", books(:emma).status
  end

  test "soft deleting a borrowed book is a conflict" do
    error = assert_raises(ConflictError) { books(:emma).soft_delete! }
    assert_equal "Book is borrowed", error.message
    assert_nil books(:emma).reload.deleted_at
  end
end
