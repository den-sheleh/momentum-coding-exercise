# Preview all emails at http://localhost:3000/rails/mailers/borrowing_mailer
class BorrowingMailerPreview < ActionMailer::Preview
  def due_soon
    BorrowingMailer.with(borrowing:).due_soon
  end

  def due_today
    BorrowingMailer.with(borrowing:).due_today
  end

  private
    def borrowing
      Borrowing.active.first || Borrowing.new(
        book: Book.new(serial_number: "000001", title: "Dune", author: "Frank Herbert"),
        reader: Reader.new(card_number: "100001", name: "Ann Reader", email: "ann@example.com"),
        borrowed_at: 27.days.ago, due_on: Date.current + 3
      )
    end
end
