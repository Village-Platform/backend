# The numbers on the home screen's emergency strip, managed from /admin/emergency_numbers.
# == Schema Information
#
# Table name: emergency_numbers
#
#  id         :bigint           not null, primary key
#  name       :string           not null
#  number     :string           not null
#  position   :integer          default(0), not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#
# Indexes
#
#  index_emergency_numbers_on_number  (number) UNIQUE
#
class EmergencyNumber < ApplicationRecord
  scope :ordered, -> { order(:position, :id) }

  normalizes :number, with: ->(value) { ArabicText.latin_digits(value.to_s).gsub(/[^\d+]/, "") }

  validates :name, presence: true, length: { maximum: 40 }
  validates :number, presence: true, uniqueness: true, length: { maximum: 20 }
  validates :position, numericality: { only_integer: true }
end
