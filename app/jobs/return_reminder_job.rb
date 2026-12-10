class ReturnReminderJob < ApplicationJob
  def perform(today = Date.current)
    remind Borrowing.due_soon(today), :due_soon, :due_soon_reminder_sent_at
    remind Borrowing.due_today(today), :due_today, :due_today_reminder_sent_at
  end

  private
    def remind(borrowings, email, sent_at)
      borrowings.find_each do |borrowing|
        BorrowingMailer.with(borrowing:).public_send(email).deliver_later
        borrowing.update!(sent_at => Time.current)
      end
    end
end
