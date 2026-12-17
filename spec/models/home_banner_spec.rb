require "rails_helper"

# == Schema Information
#
# Table name: home_banners
#
#  id          :bigint           not null, primary key
#  active      :boolean          default(TRUE), not null
#  description :text
#  destination :string
#  position    :integer          default(0), not null
#  title       :string           not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#
# Indexes
#
#  index_home_banners_on_active_and_position  (active,position)
#
RSpec.describe HomeBanner do
  def attach_image(record, fixture: "receipt.png", content_type: "image/png")
    record.image.attach(io: file_fixture(fixture).open, filename: fixture, content_type:)
  end

  it "is valid with a valid attached image" do
    banner = build(:home_banner)
    attach_image(banner)

    expect(banner).to be_valid
  end

  it "requires a title and an image" do
    banner = described_class.new(title: nil)

    expect(banner).not_to be_valid
    expect(banner.errors.attribute_names).to include(:title, :image)
  end

  it "rejects an invalid image content type" do
    banner = build(:home_banner)
    attach_image(banner, fixture: "receipt.txt", content_type: "text/plain")

    expect(banner).not_to be_valid
    expect(banner.errors[:image]).to be_present
  end

  it "rejects an image larger than the existing image attachment limit" do
    banner = build(:home_banner)
    banner.image.attach(io: StringIO.new("x" * (HomeBanner::IMAGE_MAX_SIZE + 1)),
                        filename: "large.png", content_type: "image/png")

    expect(banner).not_to be_valid
    expect(banner.errors[:image]).to be_present
  end

  it "allows an optional description and destination" do
    banner = build(:home_banner, description: nil, destination: nil)
    attach_image(banner)

    expect(banner).to be_valid
  end

  it "uses the database defaults for active and position" do
    banner = HomeBanner.new

    expect(banner.active).to be(true)
    expect(banner.position).to eq(0)
  end

  it "filters active banners" do
    active_banner = create(:home_banner)
    inactive_banner = create(:home_banner, active: false)

    expect(described_class.active).to contain_exactly(active_banner)
    expect(inactive_banner).to be_persisted
  end

  it "orders by position ascending and id descending" do
    later_position = create(:home_banner, position: 2)
    first_at_position = create(:home_banner, position: 1)
    second_at_position = create(:home_banner, position: 1)

    expect(described_class.ordered).to eq([ second_at_position, first_at_position, later_position ])
  end

  it "accepts a web link or an app screen as its destination, and nothing else" do
    %w[ https://aghour.example/x http://a.b firm:12 article:5 listing:7 category:3 ].each do |destination|
      expect(build(:home_banner, destination:)).to be_valid, destination
    end
    %w[ firm: firm:abc market ftp://x javascript:alert(1) ].each do |destination|
      expect(build(:home_banner, destination:)).not_to be_valid, destination
    end
  end

  describe "video" do
    def attach_video(record, io: file_fixture("banner.mp4").open, filename: "banner.mp4", content_type: "video/mp4")
      record.video.attach(io:, filename:, content_type:)
    end

    it "is optional: the image alone is a complete banner" do
      expect(build(:home_banner)).to be_valid
    end

    it "accepts an MP4 next to the image, which stays required as its poster" do
      banner = build(:home_banner)
      attach_video(banner)
      expect(banner).to be_valid

      without_image = described_class.new(title: "فيديو بس")
      attach_video(without_image)
      expect(without_image).not_to be_valid
      expect(without_image.errors.attribute_names).to include(:image)
    end

    it "rejects anything that is not an MP4" do
      banner = build(:home_banner)
      attach_video(banner, io: file_fixture("receipt.png").open, filename: "fake.mp4", content_type: "image/png")

      expect(banner).not_to be_valid
      expect(banner.errors[:video]).to include(I18n.t("errors.api.invalid_video_type"))
    end

    it "rejects a video over the size cap" do
      banner = build(:home_banner)
      attach_video(banner, io: StringIO.new("x" * (HomeBanner::VIDEO_MAX_SIZE + 1)), filename: "big.mp4")

      expect(banner).not_to be_valid
      expect(banner.errors[:video]).to include(I18n.t("errors.api.file_too_large", size: "10MB"))
    end
  end

  it "treats a blank destination as none" do
    expect(build(:home_banner, destination: "  ").tap(&:validate).destination).to be_nil
  end
end
