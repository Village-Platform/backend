require "rails_helper"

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
    create(:listing_favorite, user:, listing:)
    create(:listing_report, listing:, reporter: user, reason: :duplicate)

    listing.reload
    expect(listing.images.map(&:position)).to eq([ 1, 5 ])
    expect(listing.images.first.file).to be_attached
    expect(listing.category).to be_a(ListingCategory)
    expect(listing.owner.listings).to contain_exactly(listing)
    expect(user.listing_favorites.map(&:listing)).to eq([ listing ])
    expect(user.listing_reports.first).to be_duplicate
    expect(listing.category.listings).to contain_exactly(listing)
  end

  it "allows one favorite and one report per user and listing" do
    favorite = create(:listing_favorite)
    report = create(:listing_report)

    expect { create(:listing_favorite, user: favorite.user, listing: favorite.listing) }
      .to raise_error(ActiveRecord::RecordNotUnique)
    expect { create(:listing_report, reporter: report.reporter, listing: report.listing) }
      .to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "drops photos and favorites on soft delete, and keeps reports" do
    listing = create(:listing, :active, images_count: 1)
    create(:listing_favorite, listing:)
    create(:listing_report, listing:)

    listing.destroy

    expect(Listing.with_deleted.find(listing.id)).to be_deleted
    expect(ListingImage.where(listing_id: listing.id)).to be_empty
    expect(ListingFavorite.where(listing_id: listing.id)).to be_empty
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
