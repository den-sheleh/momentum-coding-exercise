class Reader < ApplicationRecord
  BORROWING_LIMIT = 5 # books one reader may hold at a time

  has_many :borrowings

  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :card_number, presence: true, format: { with: /\A\d{6}\z/ }, uniqueness: true
  validates :name, presence: true
  validates :email, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP }, uniqueness: { case_sensitive: false }
end
