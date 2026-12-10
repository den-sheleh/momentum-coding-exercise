class BorrowingMailer < ApplicationMailer
  before_action { @borrowing = params[:borrowing] }

  def due_soon
    return if @borrowing.returned? # returned after the reminder was queued

    mail to: @borrowing.reader.email, subject: %(Reminder: "#{@borrowing.book.title}" is due on #{@borrowing.due_on})
  end

  def due_today
    return if @borrowing.returned?

    mail to: @borrowing.reader.email, subject: %("#{@borrowing.book.title}" is due today)
  end
end
