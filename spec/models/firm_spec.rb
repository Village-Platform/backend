require "rails_helper"

RSpec.describe Firm, type: :model do
  describe "facebook_url" do
    it "is optional" do
      expect(build(:firm, facebook_url: nil)).to be_valid
    end

    it "accepts HTTPS Facebook URLs on the root host and subdomains" do
      [ "https://facebook.com/page", "https://www.facebook.com/page", "https://m.facebook.com/page",
        "https://www.facebook.com/p/مدرسة-أجهور/" ].each do |url|
        expect(build(:firm, facebook_url: url)).to be_valid
      end
    end

    it "rejects non-HTTPS URLs and hosts outside Facebook" do
      [ "http://facebook.com/page", "https://facebook.com.evil.tld/page", "https://notfacebook.com/page",
        "https://example.com/page", "https://user:password@facebook.com/page", "not a URL" ].each do |url|
        firm = build(:firm, facebook_url: url)
        expect(firm).not_to be_valid, "expected #{url.inspect} to be rejected"
        expect(firm.errors[:facebook_url]).to be_present
      end
    end
  end
end
