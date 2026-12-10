class Book < ApplicationRecord
  has_many :borrowings
  has_one :current_borrowing, -> { active }, class_name: "Borrowing"

  scope :kept, -> { where(deleted_at: nil) }

  validates :serial_number, presence: true, format: { with: /\A\d{6}\z/ }, uniqueness: true
  validates :title, :author, presence: true

  def status
    current_borrowing ? "borrowed" : "available"
  end

  def borrow!(reader)
    raise ConflictError, "Book is already borrowed" if current_borrowing

    create_current_borrowing!(reader:, borrowed_at: Time.current, due_on: Date.current + Borrowing::LOAN_PERIOD)
  rescue ActiveRecord::RecordNotUnique
    raise ConflictError, "Book is already borrowed"
  end

  def return!
    borrowing = current_borrowing or raise ConflictError, "Book is not borrowed"
    borrowing.update!(returned_at: Time.current)
    reset_current_borrowing
    borrowing
  end

  def soft_delete!
    raise ConflictError, "Book is borrowed" if current_borrowing

    update!(deleted_at: Time.current)
  end

  def to_param
    serial_number
  end
end
