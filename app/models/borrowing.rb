class Borrowing < ApplicationRecord
  LOAN_PERIOD = 30.days

  belongs_to :book
  belongs_to :reader

  validates :borrowed_at, :due_on, presence: true

  scope :active, -> { where(returned_at: nil) }
  scope :overdue, ->(today = Date.current) { active.where(due_on: ...today) }
  scope :due_soon, ->(today) { active.where(due_on: (today + 1)..(today + 3), due_soon_reminder_sent_at: nil) }
  scope :due_today, ->(today) { active.where(due_on: ..today, due_today_reminder_sent_at: nil) }

  def returned?
    returned_at.present?
  end

  def overdue?(today = Date.current)
    !returned? && today > due_on
  end
end
