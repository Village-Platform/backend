require "rails_helper"

# == Schema Information
#
# Table name: listings
#
#  id               :bigint           not null, primary key
#  advertiser_type  :integer
#  approved_at      :datetime
#  area_m2          :decimal(14, 2)
#  condition        :integer
#  deal_type        :integer
#  deleted_at       :datetime
#  description      :text
#  expires_at       :datetime
#  flag_reason      :string
#  flagged_at       :datetime
#  is_inspected     :boolean          default(FALSE), not null
#  location_area    :string
#  location_note    :string
#  price            :integer
#  price_type       :integer          not null
#  price_unit       :integer
#  rejection_reason :text
#  rent_period      :integer
#  rented_at        :datetime
#  reviewed_at      :datetime
#  sold_at          :datetime
#  specs            :jsonb            not null
#  status           :integer          default("pending"), not null
#  title            :string
#  total_price      :bigint
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  category_id      :bigint           not null
#  owner_id         :bigint           not null
#  reviewed_by_id   :bigint
#
# Indexes
#
#  index_listings_active_on_category_and_total_price        (category_id,total_price) WHERE (status = 1)
#  index_listings_active_on_expires_at                      (expires_at) WHERE (status = 1)
#  index_listings_on_category_id                            (category_id)
#  index_listings_on_owner_id_and_status                    (owner_id,status)
#  index_listings_on_search_text_trigram                    (translate(lower((((COALESCE(title, ''::character varying))::text || ' '::text) || COALESCE(description, ''::text))), 'أإآٱةىًٌٍَُِّْـ'::text, 'ااااهي'::text) gin_trgm_ops) USING gin
#  index_listings_on_status_and_category_id_and_created_at  (status,category_id,created_at)
#
# Foreign Keys
#
#  fk_rails_...  (category_id => listing_categories.id)
#  fk_rails_...  (owner_id => users.id)
#  fk_rails_...  (reviewed_by_id => users.id)
#
# Check Constraints
#
#  listings_price_matches_price_type  (price_type = 2 AND price IS NULL OR price_type <> 2 AND price > 0)
#
RSpec.describe Listing do
  describe "price" do
    it "is required and positive unless the item is free" do
      expect(build(:listing, price_type: :fixed, price: nil)).not_to be_valid
      expect(build(:listing, price_type: :negotiable, price: 0)).not_to be_valid
      expect(build(:listing, price_type: :negotiable, price: 250)).to be_valid
    end

    it "is absent when the item is free" do
      expect(build(:listing, :free)).to be_valid
      expect(build(:listing, price_type: :free, price: 100)).not_to be_valid
    end

    it "is enforced by the database too" do
      listing = create(:listing)

      expect { listing.update_columns(price_type: Listing.price_types[:free]) }
        .to raise_error(ActiveRecord::StatementInvalid, /listings_price_matches_price_type/)
    end
  end

  it "validates the text lengths" do
    expect(build(:listing, title: "  ab  ")).not_to be_valid
    expect(build(:listing, title: "a" * 81)).not_to be_valid
    expect(build(:listing, description: "a" * 1001)).not_to be_valid
    expect(build(:listing, location_note: "a" * 101)).not_to be_valid
  end

  it "rejects unknown enum values instead of raising" do
    listing = build(:listing, condition: "broken", price_type: "barter")

    expect(listing).not_to be_valid
    expect(listing.errors.attribute_names).to include(:condition, :price_type)
  end

  it "stores condition `new` without shadowing Listing.new" do
    listing = create(:listing, condition: :new)

    expect(listing.reload).to be_condition_new
    expect(Listing.condition_new).to contain_exactly(listing)
  end

  it "shows only active, unexpired listings in the market" do
    visible = create(:listing, :active)
    create(:listing)
    create(:listing, :sold)
    create(:listing, :expired)
    create(:listing, :active, expires_at: 1.minute.ago) # not yet marked expired by the daily job

    expect(Listing.visible).to contain_exactly(visible)
  end

  it "loads its relationships, photos in order" do
    listing = create(:listing, images_count: 2)
    listing.images.first.update!(position: 5)
    user = create(:user)
    create(:favorite, user:, favoritable: listing)
    create(:listing_report, listing:, reporter: user, reason: :duplicate)

    listing.reload
    expect(listing.images.map(&:position)).to eq([ 1, 5 ])
    expect(listing.images.first.file).to be_attached
    expect(listing.category).to be_a(ListingCategory)
    expect(listing.owner.listings).to contain_exactly(listing)
    expect(user.favorites.map(&:favoritable)).to eq([ listing ])
    expect(user.listing_reports.first).to be_duplicate
    expect(listing.category.listings).to contain_exactly(listing)
  end

  it "allows one favorite and one report per user and listing" do
    favorite = create(:favorite)
    report = create(:listing_report)

    expect { create(:favorite, user: favorite.user, favoritable: favorite.favoritable) }
      .to raise_error(ActiveRecord::RecordNotUnique)
    expect { create(:listing_report, reporter: report.reporter, listing: report.listing) }
      .to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "drops photos and favorites on soft delete, and keeps reports" do
    listing = create(:listing, :active, images_count: 1)
    create(:favorite, favoritable: listing)
    create(:listing_report, listing:)

    listing.destroy

    expect(Listing.with_deleted.find(listing.id)).to be_deleted
    expect(ListingImage.where(listing_id: listing.id)).to be_empty
    expect(Favorite.where(favoritable: listing)).to be_empty
    expect(ListingReport.where(listing_id: listing.id).first.listing).to eq(listing)
  end

  it "keeps a category that still has listings" do
    listing = create(:listing)

    expect(listing.category.destroy).to be(false)
    expect(listing.category.errors).to be_present
  end

  describe ListingImage do
    it "accepts PNG, JPEG and WEBP up to 5MB only" do
      text = build(:listing_image, file: Rack::Test::UploadedFile.new(file_fixture("receipt.txt"), "text/plain"))

      expect(build(:listing_image)).to be_valid
      expect(text).not_to be_valid
      expect(build(:listing_image, file: nil)).not_to be_valid
    end
  end
end
