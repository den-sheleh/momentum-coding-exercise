class Book < ApplicationRecord
  has_many :borrowings
  has_one :current_borrowing, -> { active }, class_name: "Borrowing"

  scope :kept, -> { where(deleted_at: nil) }

  normalizes :title, :author, with: ->(value) { value.strip }

  validates :serial_number, presence: true, format: { with: /\A\d{6}\z/ }, uniqueness: true
  validates :title, :author, presence: true

  def status
    current_borrowing ? "borrowed" : "available"
  end

  # Locks the book, then the reader, so concurrent borrows and deletes see each other.
  def borrow!(reader)
    with_lock do
      raise ActiveRecord::RecordNotFound.new("Book is deleted", "Book") if deleted_at
      raise ConflictError, "Book is already borrowed" if current_borrowing

      reader.with_lock do
        raise ConflictError, "Reader has overdue books" if reader.borrowings.overdue.exists?
        raise ConflictError, "Reader already has #{Reader::BORROWING_LIMIT} books" if reader.borrowings.active.count >= Reader::BORROWING_LIMIT

        create_current_borrowing!(reader:, borrowed_at: Time.current, due_on: Date.current + Borrowing::LOAN_PERIOD)
      end
    end
  rescue ActiveRecord::RecordNotUnique
    raise ConflictError, "Book is already borrowed"
  end

  def return!
    with_lock do
      borrowing = current_borrowing or raise ConflictError, "Book is not borrowed"
      borrowing.update!(returned_at: Time.current)
      reset_current_borrowing
      borrowing
    end
  end

  def soft_delete!
    with_lock do
      raise ConflictError, "Book is borrowed" if current_borrowing

      update!(deleted_at: Time.current)
    end
  end

  def to_param
    serial_number
  end
end
