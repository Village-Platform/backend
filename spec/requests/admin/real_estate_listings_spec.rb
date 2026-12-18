require "rails_helper"

RSpec.describe "Admin real estate listings", type: :request do
  before { sign_in_admin }

  it "shows the deal, the area in every unit and the attributes, with a 60-day note" do
    listing = create(:listing, :farm_land, location_area: "حوض الشيخ")

    get "/admin/listings/#{listing.id}"

    expect(response.body).to include("البيع", "المالك", "القيراط", "حوض الشيخ", "١٢ قيراط · ٠٫٥ فدان · ٢٨٨ سهم · ≈ ٢٬١٠٠ م²",
                                     "ترعة", "مسجل", "لمدة 60 يوماً", "٣٠٠٬٠٠٠ ج للقيراط · إجمالي ٣٫٦ مليون")
    expect(response.body).to include("معلومات المساحة أو السعر غير منطقية", "إعلان وهمي") # reject presets
  end

  it "marks a listing inspected and back" do
    listing = create(:listing, :flat, :active)

    patch "/admin/listings/#{listing.id}/inspection"
    expect(listing.reload.is_inspected).to be(true)
    follow_redirect!
    expect(response.body).to include("تمت المعاينة")

    patch "/admin/listings/#{listing.id}/inspection"
    expect(listing.reload.is_inspected).to be(false)
  end

  it "filters the list by the rented status" do
    create(:listing, :flat, status: :rented, rented_at: Time.current, title: "شقة اتأجرت")
    create(:listing, :flat, :active, title: "شقة لسه متاحة")

    get "/admin/listings", params: { status: "rented" }

    expect(response.body).to include("شقة اتأجرت", "اتأجر")
    expect(response.body).not_to include("شقة لسه متاحة")
  end
end
