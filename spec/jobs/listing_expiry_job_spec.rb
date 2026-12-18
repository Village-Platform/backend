require "rails_helper"

RSpec.describe ListingExpiryJob, type: :job do
  let(:owner) { create(:user) }
  let(:approved_on) { Time.zone.local(2026, 11, 1, 14) }

  # Approved on Nov 1 at 14:00: expires on Dec 1 at 14:00 (Cairo; no DST change in between).
  def approved_listing(**attributes)
    travel_to(approved_on) do
      create(:listing, :active, owner:, title: "تلاجة توشيبا", **attributes)
    end
  end

  def run_at(time)
    travel_to(time) { described_class.perform_now }
  end

  def notifications(kind) = owner.notifications.where(kind:)

  it "expires a listing once expires_at has passed, and tells the owner once" do
    listing = approved_listing

    expect(run_at(Time.zone.local(2026, 12, 1, 3))).to include(expired: 0)
    expect(listing.reload).to be_active

    expect(run_at(Time.zone.local(2026, 12, 2, 3))).to include(expired: 1)
    expect(listing.reload).to be_expired
    expect(Listing.visible).not_to include(listing)

    run_at(Time.zone.local(2026, 12, 3, 3))
    notification = notifications(:listing_expired).sole
    expect(notification.body).to eq("إعلانك «تلاجة توشيبا» خلص. جدّده لو لسه عايز تبيع.")
    expect(notification.data).to include("screen" => "my_listing", "id" => listing.id.to_s, "type" => "listing_status")
  end

  it "reminds 3 days before expiry, once" do
    listing = approved_listing

    run_at(Time.zone.local(2026, 11, 27, 3)) # 4 days 11 hours left
    expect(notifications(:listing_expiring)).to be_empty

    run_at(Time.zone.local(2026, 11, 28, 3)) # 3 days 11 hours left
    expect(notifications(:listing_expiring)).to be_empty

    run_at(Time.zone.local(2026, 11, 29, 3)) # 2 days 11 hours left
    run_at(Time.zone.local(2026, 11, 30, 3))
    run_at(Time.zone.local(2026, 12, 1, 3))

    reminder = notifications(:listing_expiring).sole
    expect(reminder.body).to eq("إعلانك «تلاجة توشيبا» هيخلص بعد ٣ أيام. لو لسه عايز تبيع، جدّده من إعلاناتي.")
    expect(reminder.data).to include("listing_id" => listing.id)
    expect(listing.reload).to be_active
  end

  it "starts a new cycle when the owner renews" do
    listing = approved_listing
    run_at(Time.zone.local(2026, 11, 29, 3))
    run_at(Time.zone.local(2026, 12, 2, 3))
    expect(listing.reload).to be_expired

    travel_to(Time.zone.local(2026, 12, 2, 9)) { Listings::Renew.call(listing:) }
    expect(listing.reload.expires_at).to eq(Time.zone.local(2027, 1, 1, 9))

    run_at(Time.zone.local(2026, 12, 30, 3))
    run_at(Time.zone.local(2027, 1, 2, 3))

    expect(notifications(:listing_expiring).count).to eq(2)
    expect(notifications(:listing_expired).count).to eq(2)
    expect(listing.reload).to be_expired
  end

  it "leaves pending, sold and already expired listings alone" do
    travel_to(approved_on) do
      create(:listing, owner:)
      create(:listing, :sold, owner:, expires_at: 1.day.from_now)
      create(:listing, :expired, owner:)
    end

    run_at(Time.zone.local(2026, 12, 2, 3))

    expect(owner.notifications).to be_empty
    expect(Listing.group(:status).count).to eq("pending" => 1, "sold" => 1, "expired" => 1)
  end

  it "is idempotent and works through many listings in batches" do
    stub_const("ListingExpiryJob::BATCH_SIZE", 2)
    listings = Array.new(5) { approved_listing }

    first = run_at(Time.zone.local(2026, 12, 2, 3))
    second = run_at(Time.zone.local(2026, 12, 2, 3, 5))

    expect(first).to eq(expired: 5, reminded: 0, wanted_expired: 0)
    expect(second).to eq(expired: 0, reminded: 0, wanted_expired: 0)
    expect(listings.map { _1.reload.status }.uniq).to eq([ "expired" ])
    expect(notifications(:listing_expired).count).to eq(5)
  end

  it "posts a summary to Slack" do
    approved_listing
    allow(SlackActivity).to receive(:listings_expired)

    run_at(Time.zone.local(2026, 12, 2, 3))

    expect(SlackActivity).to have_received(:listings_expired).with(expired: 1, reminded: 0, wanted_expired: 0)
  end
end
