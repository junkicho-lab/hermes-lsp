class RawItem < ApplicationRecord
  STATUSES = %w[captured ingested].freeze

  validates :path, presence: true, uniqueness: true
  validates :status, inclusion: { in: STATUSES }

  scope :unprocessed, -> { where(status: "captured") }
end
