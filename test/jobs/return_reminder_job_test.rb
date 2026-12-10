require "test_helper"

class ReturnReminderJobTest < ActiveJob::TestCase
  include ActionMailer::TestHelper

  setup do
    borrowings(:emma_by_bob).update!(due_today_reminder_sent_at: Time.current) # overdue in 2027; keep it out of these runs
    travel_to(Time.utc(2027, 1, 1, 10)) { @borrowing = books(:dune).borrow!(readers(:ann)) }
  end

  def run_on(date)
    travel_to(date.in_time_zone.change(hour: 8)) { ReturnReminderJob.perform_now }
  end

  test "sends nothing four days before the due date" do
    assert_no_enqueued_emails { run_on Date.new(2027, 1, 27) }
  end

  test "sends a due soon reminder three days before the due date" do
    assert_enqueued_email_with BorrowingMailer, :due_soon, params: { borrowing: @borrowing } do
      run_on Date.new(2027, 1, 28)
    end
    assert_enqueued_emails 1
    assert @borrowing.reload.due_soon_reminder_sent_at
  end

  test "does not repeat a reminder on a rerun" do
    run_on Date.new(2027, 1, 28)

    assert_no_enqueued_emails { run_on Date.new(2027, 1, 28) }
    assert_no_enqueued_emails { run_on Date.new(2027, 1, 29) }
  end

  test "catches up a missed due soon reminder" do
    assert_enqueued_email_with BorrowingMailer, :due_soon, params: { borrowing: @borrowing } do
      run_on Date.new(2027, 1, 30)
    end
  end

  test "sends a due today reminder on the due date" do
    run_on Date.new(2027, 1, 28)

    assert_enqueued_email_with BorrowingMailer, :due_today, params: { borrowing: @borrowing } do
      run_on Date.new(2027, 1, 31)
    end
    assert_enqueued_emails 2
    assert @borrowing.reload.due_today_reminder_sent_at
  end

  test "catches up a missed due today reminder" do
    run_on Date.new(2027, 1, 28)

    assert_enqueued_email_with BorrowingMailer, :due_today, params: { borrowing: @borrowing } do
      run_on Date.new(2027, 2, 2)
    end
    assert_no_enqueued_emails { run_on Date.new(2027, 2, 3) }
  end

  test "sends nothing for a returned book" do
    travel_to(Time.utc(2027, 1, 20, 10)) { books(:dune).return! }

    assert_no_enqueued_emails do
      run_on Date.new(2027, 1, 28)
      run_on Date.new(2027, 1, 31)
    end
  end

  test "runs daily at 08:00 UTC" do
    schedule = YAML.load_file(Rails.root.join("config/schedule.yml"))

    assert_equal({ "cron" => "0 8 * * * UTC", "class" => "ReturnReminderJob" }, schedule["return_reminders"])
  end
end
