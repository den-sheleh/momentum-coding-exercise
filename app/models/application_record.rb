class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  PER_PAGE = 50 # records in one page of a list

  scope :page, ->(number) { limit(PER_PAGE).offset((number - 1) * PER_PAGE) }
end
