require "rails_helper"

# طلبات الشراء والإيجار: residents say what property they are looking for; others who have it get in touch.
RSpec.describe "Wanted requests", type: :request do
  let(:owner) { create(:user, name: "أبو علي السيد", phone: "01012345678") }
  let(:neighbour) { create(:user) }
  let(:reviewer) { create(:user, :super_admin) }

  def request_params(**overrides)
    { category_id: real_estate_category("flat").id, deal_type: "rent", title: "مطلوب شقة إيجار لعريس",
      details: "أوضتين أو ٣، دور أول أو تاني", budget_max: 2000, area_min: 90, area_max: 140,
      attributes: { rooms: "2", furnishing: "empty" } }.merge(overrides)
  end

  def create_request(user: owner, **overrides)
    post "/api/v1/wanted_requests", params: { wanted_request: request_params(**overrides) }, headers: auth_headers(user), as: :json
  end

  def approved(**attrs)
    create_request(**attrs)
    WantedRequest.find(json.dig("data", "id")).tap { WantedRequests::Review.approve(request: _1, reviewer:) }
  end

  it "creates a request pending review, with its facts" do
    create_request

    expect(response).to have_http_status(:created)
    expect(json["data"]).to include(
      "status" => "pending", "deal_type" => "rent", "sub_type" => "flat", "budget_max" => 2000,
      "area_min_m2" => 90.0, "area_max_m2" => 140.0, "attributes" => { "rooms" => 2, "furnishing" => "empty" },
      "facts" => [ "من ٩٠ لـ ١٤٠ م²", "أوضتين", "فاضية", "لحد ٢٬٠٠٠ ج في الشهر" ], "mine" => true
    )
  end

  it "takes the area in قيراط for land" do
    create_request(category_id: real_estate_category("farm_land").id, deal_type: "buy", title: "مطلوب أرض زراعية للشراء",
                   area_min: nil, area_max: "12", area_unit: "qirat", attributes: { irrigation: "canal" }, budget_max: 3_000_000)

    expect(json["data"]).to include("area_max_m2" => 2100.36)
    expect(json.dig("data", "facts")).to eq([ "لحد ١٢ قيراط", "ري ترعة", "لحد ٣ مليون ج" ])
  end

  it "checks the attributes like a listing's, none of them required" do
    create_request(attributes: { rooms: "50", pool: "yes" })

    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig("error", "details")).to include(
      "attributes.rooms" => [ "عدد الأوض لازم يكون رقم صحيح من ١ لـ ٢٠" ],
      "attributes.pool" => [ "الحقل ده مش موجود في القسم ده" ]
    )

    create_request(attributes: {}, area_min: 200, area_max: 100)
    expect(json.dig("error", "details")).to eq("area_max_m2" => [ "أقل مساحة لازم تكون أصغر من أكبر مساحة" ])
  end

  it "needs a real estate sub-type and a signed-in user" do
    create_request(category_id: create(:listing_category).id)
    expect(json.dig("error", "details", "category")).to eq([ "اختار نوع العقار (شقة، بيت، أرض…)" ])

    post "/api/v1/wanted_requests", params: { wanted_request: request_params }, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it "keeps a user to three open requests" do
    3.times { create_request }
    create_request

    expect(response).to have_http_status(:forbidden)
    expect(json.dig("error", "code")).to eq("wanted_limit_reached")
  end

  describe "the list" do
    it "shows approved, unexpired requests, filtered by sub-type and deal" do
      flat = approved
      farm = approved(category_id: real_estate_category("farm_land").id, deal_type: "buy", title: "مطلوب أرض زراعية", attributes: {})
      create_request(title: "مطلوب شقة لسه بتتراجع")

      get "/api/v1/wanted_requests", headers: auth_headers(neighbour)
      expect(json["data"].map { _1["id"] }).to eq([ farm.id, flat.id ])
      expect(response.body).not_to include(owner.phone)

      get "/api/v1/wanted_requests", params: { deal_type: "rent" }, headers: auth_headers(neighbour)
      expect(json["data"].map { _1["id"] }).to eq([ flat.id ])

      get "/api/v1/wanted_requests", params: { sub_type: "farm_land" }, headers: auth_headers(neighbour)
      expect(json["data"].map { _1["id"] }).to eq([ farm.id ])

      get "/api/v1/wanted_requests", params: { category_id: real_estate_category.id }, headers: auth_headers(neighbour)
      expect(json["data"].size).to eq(2)

      travel_to(31.days.from_now) do
        get "/api/v1/wanted_requests", headers: auth_headers(neighbour)
        expect(json["data"]).to be_empty
      end
    end

    it "shows the requester all of their own, closes one, and refuses to close it twice" do
      request = approved
      create_request(title: "مطلوب شقة تانية للإيجار")

      get "/api/v1/me/wanted_requests", headers: auth_headers(owner)
      expect(json["data"].map { _1["status"] }).to eq(%w[ pending active ])

      post "/api/v1/me/wanted_requests/#{request.id}/close", headers: auth_headers(owner)
      expect(json["data"]).to include("status" => "closed")

      post "/api/v1/me/wanted_requests/#{request.id}/close", headers: auth_headers(owner)
      expect(json.dig("error", "code")).to eq("wanted_request_not_open")

      post "/api/v1/me/wanted_requests/#{request.id}/close", headers: auth_headers(neighbour)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "عندي اللي بيدوّر عليه" do
    it "gives a signed-in neighbour the requester's phone and a WhatsApp link about the request" do
      request = approved

      get "/api/v1/wanted_requests/#{request.id}/contact", headers: auth_headers(neighbour)

      message = "السلام عليكم، بخصوص طلبك «مطلوب شقة إيجار لعريس» على تطبيق أجهور الكبرى: عندي اللي بتدوّر عليه."
      expect(json["data"]).to include("phone" => "01012345678", "first_name" => "أبو علي", "message" => message,
                                      "whatsapp_link" => "https://wa.me/201012345678?text=#{ERB::Util.url_encode(message)}")
    end

    it "is for signed-in users other than the requester, on a request that is shown" do
      request = approved

      get "/api/v1/wanted_requests/#{request.id}/contact"
      expect(response).to have_http_status(:unauthorized)

      get "/api/v1/wanted_requests/#{request.id}/contact", headers: auth_headers(owner)
      expect(response).to have_http_status(:forbidden)

      request.update!(status: :closed)
      get "/api/v1/wanted_requests/#{request.id}/contact", headers: auth_headers(neighbour)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "review" do
    it "approves for 30 days and tells the requester" do
      create_request
      request = WantedRequest.last

      patch "/api/v1/admin/wanted_requests/#{request.id}/approve", headers: auth_headers(reviewer)

      expect(json["data"]).to include("status" => "active")
      expect(request.reload.expires_at).to be_within(1.minute).of(30.days.from_now)
      notification = owner.notifications.last
      expect(notification).to have_attributes(kind: "wanted_request_approved", title: "طلبك اتنشر")
      expect(notification.data).to include("screen" => "my_wanted_request", "id" => request.id.to_s)
    end

    it "rejects with a reason the requester sees" do
      create_request
      request = WantedRequest.last

      get "/api/v1/admin/wanted_requests", headers: auth_headers(reviewer)
      expect(json.dig("meta", "rejection_reasons")).to include("إعلان وهمي")
      expect(json.dig("data", 0, "owner", "phone")).to eq("01012345678")

      patch "/api/v1/admin/wanted_requests/#{request.id}/reject", params: { reason: "الطلب مش واضح" }, headers: auth_headers(reviewer), as: :json

      expect(json["data"]).to include("status" => "rejected", "rejection_reason" => "الطلب مش واضح")
      expect(owner.notifications.last.body).to eq("طلبك «مطلوب شقة إيجار لعريس» متنشرش: الطلب مش واضح")
    end

    it "is for reviewers only" do
      create_request
      get "/api/v1/admin/wanted_requests", headers: auth_headers(neighbour)

      expect(response).to have_http_status(:forbidden)
    end

    it "expires with the daily job after 30 days" do
      request = approved

      travel_to(31.days.from_now) { expect(ListingExpiryJob.perform_now).to include(wanted_expired: 1) }
      expect(request.reload).to be_expired
    end
  end

  describe "the dashboard" do
    before { sign_in_admin }

    it "lists, approves and rejects requests" do
      create_request
      request = WantedRequest.last

      get "/admin/wanted_requests"
      expect(response.body).to include("مطلوب شقة إيجار لعريس")

      get "/admin/wanted_requests/#{request.id}"
      expect(response.body).to include("أوضتين", "لحد ٢٬٠٠٠ ج في الشهر")

      patch "/admin/wanted_requests/#{request.id}/approve"
      expect(request.reload).to be_active

      patch "/admin/wanted_requests/#{request.id}/reject", params: { preset: "إعلان وهمي" }
      expect(request.reload).to have_attributes(status: "rejected", rejection_reason: "إعلان وهمي")
    end

    it "shows waiting requests in the review queue" do
      create_request

      get "/admin/reviews"
      expect(response.body).to include("مطلوب شقة إيجار لعريس")
    end
  end

  it "takes a deleted account's requests down" do
    request = create(:wanted_request, :active)
    Users::DeleteAccount.call(user: request.owner)

    expect(WantedRequest.exists?(request.id)).to be(false)
    get "/api/v1/wanted_requests/#{request.id}/contact", headers: auth_headers(create(:user))
    expect(response).to have_http_status(:not_found)
  end
end
