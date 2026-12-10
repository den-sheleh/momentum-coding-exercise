class Book < ApplicationRecord
  scope :kept, -> { where(deleted_at: nil) }

  validates :serial_number, presence: true, format: { with: /\A\d{6}\z/ }, uniqueness: true
  validates :title, :author, presence: true

  def soft_delete!
    update!(deleted_at: Time.current)
  end

  def to_param
    serial_number
  end
end
