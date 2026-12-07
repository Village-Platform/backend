require "rails_helper"

RSpec.describe FirmSerializer do
  it "exposes Facebook while retaining WhatsApp" do
    firm = create(:firm, whatsapp: "01099999999", facebook_url: "https://www.facebook.com/example")

    result = described_class.render(firm)

    expect(result).to include(whatsapp: "01099999999", facebook_url: "https://www.facebook.com/example")
  end
end
