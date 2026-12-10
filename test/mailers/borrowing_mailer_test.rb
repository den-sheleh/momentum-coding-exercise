require "test_helper"

class BorrowingMailerTest < ActionMailer::TestCase
  setup { @borrowing = borrowings(:emma_by_bob) }

  test "due soon" do
    mail = BorrowingMailer.with(borrowing: @borrowing).due_soon

    assert_equal [ "bob@example.com" ], mail.to
    assert_equal [ "library@example.com" ], mail.from
    assert_equal "Reminder: \"Emma\" is due on #{@borrowing.due_on}", mail.subject
    assert_reminder_body mail
  end

  test "due today" do
    travel_to @borrowing.due_on do
      mail = BorrowingMailer.with(borrowing: @borrowing).due_today

      assert_equal [ "bob@example.com" ], mail.to
      assert_equal "\"Emma\" is due today", mail.subject
      assert_reminder_body mail
    end
  end

  test "due today sent late names the missed due date" do
    travel_to @borrowing.due_on + 2 do
      mail = BorrowingMailer.with(borrowing: @borrowing).due_today

      assert_equal "\"Emma\" was due on #{@borrowing.due_on}", mail.subject
      assert_reminder_body mail
      assert_includes mail.text_part.body.to_s, "was due on"
    end
  end

  test "sends nothing once the book is returned" do
    returned = borrowings(:dune_returned)

    assert_no_emails do
      BorrowingMailer.with(borrowing: returned).due_soon.deliver_now
      BorrowingMailer.with(borrowing: returned).due_today.deliver_now
    end
  end

  private
    def assert_reminder_body(mail)
      assert_equal 2, mail.parts.size
      [ mail.text_part, mail.html_part ].each do |part|
        body = part.body.to_s
        assert_includes body, "Bob Reader"
        assert_includes body, "Emma"
        assert_includes body, "Jane Austen"
        assert_includes body, @borrowing.due_on.to_s
      end
    end
end
