require "rails_helper"

RSpec.describe EmergencyNumber do
  def build_number(**attributes) = described_class.new({ name: "الإسعاف", number: "123" }.merge(attributes))

  it "defaults to the last section, no filters and the phone icon" do
    number = build_number
    expect(number).to be_valid
    expect(number).to have_attributes(category: "other", tags: [], icon: "phone", show_on_home: false)
  end

  it "keeps known filter tags once, in TAGS order, dropping the dashboard's blank value" do
    number = build_number(tags: [ "", "health", "nope", "immediate", "health" ])
    expect(number.tags).to eq(%w[ immediate health ])
  end

  it "keeps digits only in both numbers and blanks out an empty second number" do
    number = build_number(number: "٠١٢٢ ١١١-٠٠٠٠", alternative_number: " ")
    expect(number.number).to eq("01221110000")
    expect(number.alternative_number).to be_nil

    expect(build_number(alternative_number: "013 322 2979").alternative_number).to eq("0133222979")
  end

  it "accepts only the fixed sections and icons" do
    expect(build_number(category: "critical", icon: "ambulance")).to be_valid
    expect(build_number(category: "hospitals")).not_to be_valid
    expect(build_number(icon: "rocket")).not_to be_valid
  end

  it "shows the short label on Home, or the name without one" do
    expect(build_number(home_label: "  النجدة ").home_title).to eq("النجدة")
    expect(build_number(home_label: "").home_title).to eq("الإسعاف")
  end

  it "names every section, filter and icon in Arabic" do
    described_class::CATEGORIES.each { expect(described_class.category_name(_1)).not_to include("translation missing") }
    described_class::TAGS.each { expect(described_class.tag_name(_1)).not_to include("translation missing") }
    described_class::ICONS.each { expect(described_class.icon_name(_1)).not_to include("translation missing") }
  end
end
