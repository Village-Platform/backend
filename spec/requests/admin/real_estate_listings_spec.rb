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

  it "splits the list into real estate and the rest of the market, by sub-type and deal" do
    flat = create(:listing, :flat, :active, title: "شقة للإيجار")
    land = create(:listing, :farm_land, :active, title: "أرض على الطريق")
    create(:listing, :active, title: "موبايل مستعمل")

    get "/admin/listings", params: { section: "real_estate" }
    expect(response.body).to include("شقة للإيجار", "أرض على الطريق", "عقارات وأراضي")
    expect(response.body).not_to include("موبايل مستعمل")

    get "/admin/listings", params: { section: "real_estate", category_id: flat.category_id }
    expect(response.body).to include("شقة للإيجار")
    expect(response.body).not_to include("أرض على الطريق")

    get "/admin/listings", params: { section: "real_estate", deal_type: land.deal_type }
    expect(response.body).to include("أرض على الطريق")
    expect(response.body).not_to include("شقة للإيجار")

    get "/admin/listings", params: { section: "market" }
    expect(response.body).to include("موبايل مستعمل")
    expect(response.body).not_to include("شقة للإيجار", "أرض على الطريق")
  end

  it "shows the market and real estate on the dashboard" do
    create(:listing, :flat, :active)
    create(:listing, :farm_land)
    create(:listing, :active)

    get "/admin"

    expect(response.body).to include("إعلانات السوق بانتظار المراجعة", "طلبات الشراء والإيجار بانتظار المراجعة",
                                     "عقارات وأراضي منشورة", "عقارات اتأجرت", "العقارات حسب النوع", "شقة")
    tile = Nokogiri::HTML(response.body).css(".stat").find { _1.at_css(".label").text == "عقارات وأراضي منشورة" }
    expect(tile.at_css(".value").text).to eq("1")
    expect(tile.text).to include("1 بانتظار المراجعة")
  end
end
