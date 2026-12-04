# == Schema Information
#
# Table name: firm_advertisements
#
#  id         :bigint           not null, primary key
#  active     :boolean          default(TRUE), not null
#  position   :integer          default(0), not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  firm_id    :bigint           not null
#
# Indexes
#
#  index_active_firm_advertisements_on_firm_id       (firm_id) UNIQUE WHERE (active = true)
#  index_firm_advertisements_on_active_and_position  (active,position)
#  index_firm_advertisements_on_firm_id              (firm_id)
#
# Foreign Keys
#
#  fk_rails_...  (firm_id => firms.id)
#
class FirmAdvertisement < ApplicationRecord
  belongs_to :firm

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(:position, id: :desc) }
  scope :for_visible_firms, -> { active.joins(:firm).merge(Firm.visible).includes(:firm) }

  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :firm_id, uniqueness: { conditions: -> { where(active: true) }, if: :active? }
end
