require "rails_helper"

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
RSpec.describe FirmAdvertisement do
  it "is valid when linked to an existing firm" do
    expect(build(:firm_advertisement, firm: create(:firm))).to be_valid
  end

  it "requires a firm" do
    expect(build(:firm_advertisement, firm: nil)).not_to be_valid
  end

  it "rejects a second active advertisement for the same firm" do
    firm = create(:firm)
    create(:firm_advertisement, firm:)

    duplicate = build(:firm_advertisement, firm:)
    expect(duplicate).not_to be_valid
    expect(duplicate.errors[:firm_id]).to be_present
  end

  it "allows multiple inactive placements and a new active placement" do
    firm = create(:firm)
    create(:firm_advertisement, firm:, active: false)
    create(:firm_advertisement, firm:, active: false)

    expect(build(:firm_advertisement, firm:)).to be_valid
  end

  it "belongs to a firm" do
    advertisement = build(:firm_advertisement)

    expect(advertisement.firm).to be_a(Firm)
  end

  it "uses the database defaults for active and position" do
    advertisement = FirmAdvertisement.new

    expect(advertisement.active).to be(true)
    expect(advertisement.position).to eq(0)
  end

  it "filters active placements" do
    active_ad = create(:firm_advertisement)
    create(:firm_advertisement, active: false)

    expect(described_class.active).to contain_exactly(active_ad)
  end

  it "orders by position ascending and id descending" do
    later_position = create(:firm_advertisement, position: 2)
    first_at_position = create(:firm_advertisement, position: 1)
    second_at_position = create(:firm_advertisement, position: 1)

    expect(described_class.ordered).to eq([ second_at_position, first_at_position, later_position ])
  end

  it "only selects active placements whose firms are visible" do
    visible_firm = create(:firm, status: :active)
    hidden_firm = create(:firm, status: :pending)
    visible_ad = create(:firm_advertisement, firm: visible_firm)
    create(:firm_advertisement, firm: hidden_firm)
    create(:firm_advertisement, firm: visible_firm, active: false)

    expect(described_class.for_visible_firms).to contain_exactly(visible_ad)
  end
end
