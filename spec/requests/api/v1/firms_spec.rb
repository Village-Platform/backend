require "rails_helper"

RSpec.describe "Firms API", type: :request do
  let(:category) { create(:category) }
  let(:owner) { create(:user, :subscribed) }
  let(:super_admin) { create(:user, :super_admin) }

  describe "GET /api/v1/firms" do
    it "shows only active firms to the public" do
      create(:firm, name: "Visible", category:)
      create(:firm, :pending, name: "Pending", category:)

      get "/api/v1/firms"

      expect(json["data"].map { _1["name"] }).to eq([ "Visible" ])
    end

    it "lets owners see their own pending firms" do
      create(:firm, :pending, name: "Mine", owner:, category:)

      get "/api/v1/firms", params: { mine: true }, headers: auth_headers(owner)

      expect(json["data"].map { _1["name"] }).to eq([ "Mine" ])
    end

    it "lists only active firms to owners and super admins too" do
      create(:firm, name: "Visible", category:)
      create(:firm, :pending, name: "Own pending", owner:, category:)
      create(:firm, name: "Suspended", status: :suspended, category:)

      [ owner, super_admin ].each do |user|
        get "/api/v1/firms", headers: auth_headers(user)
        expect(json["data"].map { _1["name"] }).to eq([ "Visible" ])

        get "/api/v1/categories/#{category.id}/firms", headers: auth_headers(user)
        expect(json["data"].map { _1["name"] }).to eq([ "Visible" ])
      end
    end

    it "still lets the super admin open a pending firm" do
      firm = create(:firm, :pending, category:)
      get "/api/v1/firms/#{firm.id}", headers: auth_headers(super_admin)
      expect(response).to have_http_status(:ok)
    end

    it "filters by category through the nested route and searches by name" do
      other = create(:category)
      create(:firm, name: "Pharmacy Nour", category:)
      create(:firm, name: "Clinic", category:)
      create(:firm, name: "Pharmacy Other", category: other)

      get "/api/v1/categories/#{category.id}/firms", params: { q: "pharm" }

      expect(json["data"].map { _1["name"] }).to eq([ "Pharmacy Nour" ])
    end

    it "keeps the name order unless sort=random is asked for" do
      %w[Charlie Alpha Bravo].each { create(:firm, name: _1, category:) }

      get "/api/v1/firms"

      expect(json["data"].map { _1["name"] }).to eq(%w[Alpha Bravo Charlie])
    end

    it "returns a random sample of visible firms with sort=random" do
      names = (1..10).map { "Firm #{_1}" }
      names.each { create(:firm, name: _1, category:) }
      create(:firm, :pending, name: "Pending", category:)

      samples = Array.new(20) do
        get "/api/v1/firms", params: { sort: "random", per_page: 3 }
        expect(json["meta"]["total"]).to eq(10)
        json["data"].map { _1["name"] }
      end

      expect(samples).to all(have_attributes(size: 3))
      expect(samples.flatten).to all(be_in(names))
      # 20 draws of 3 out of 10 landing on one same ordered trio: about 1 in 720^19.
      expect(samples.uniq.size).to be > 1
    end

    it "hides pending firms from other users on show" do
      firm = create(:firm, :pending, category:)
      get "/api/v1/firms/#{firm.id}", headers: auth_headers(create(:user))
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST /api/v1/firms" do
    let(:params) { { firm: { name: "صيدلية النور", category_id: category.id, status: "active" } } }

    it "lets a subscribed firm admin publish directly (status is not assignable by owners)" do
      post "/api/v1/firms", params: { firm: params[:firm].merge(status: "suspended") }, headers: auth_headers(owner), as: :json

      expect(response).to have_http_status(:created)
      expect(json.dig("data", "status")).to eq("active")
      expect(json.dig("data", "owner_id")).to eq(owner.id)
    end

    it "stores the phone in its normalized local form" do
      post "/api/v1/firms", params: { firm: params[:firm].merge(phone: "+20 10 1234-5678") },
                            headers: auth_headers(owner), as: :json

      expect(response).to have_http_status(:created)
      expect(json.dig("data", "phone")).to eq("01012345678")
      expect(Firm.find(json.dig("data", "id")).phone).to eq("01012345678")
    end

    it "submits the firm for review when the firm admin's subscription expired" do
      unsubscribed = create(:user, :firm_admin)
      create(:subscription, :expired, user: unsubscribed)

      post "/api/v1/firms", params:, headers: auth_headers(unsubscribed), as: :json

      expect(response).to have_http_status(:created)
      expect(json.dig("data", "status")).to eq("pending")
    end

    it "enforces the plan's max_firms" do
      create(:firm, owner:, category:) # plan allows 1

      post "/api/v1/firms", params:, headers: auth_headers(owner), as: :json

      expect(json.dig("error", "code")).to eq("subscription_required")
    end

    it "accepts Facebook and WhatsApp contact fields and returns them" do
      post "/api/v1/firms", params: {
        firm: params[:firm].merge(whatsapp: "01099999999", facebook_url: "https://m.facebook.com/example")
      }, headers: auth_headers(owner), as: :json

      expect(response).to have_http_status(:created)
      expect(json.dig("data", "whatsapp")).to eq("01099999999")
      expect(json.dig("data", "facebook_url")).to eq("https://m.facebook.com/example")
    end

    it "rejects a Facebook URL that is not HTTPS or on a Facebook host" do
      post "/api/v1/firms", params: {
        firm: params[:firm].merge(facebook_url: "https://facebook.com.evil.tld/page")
      }, headers: auth_headers(owner), as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(Firm.count).to eq(0)
    end
  end

  describe "visibility after subscription expiry" do
    it "keeps showing active firms whose owner subscription expired" do
      firm = create(:firm, name: "Expired owner", category:)
      firm.owner.subscriptions.update_all(ends_at: 1.minute.ago)

      get "/api/v1/firms"

      expect(json["data"].map { _1["id"] }).to eq([ firm.id ])
    end

    it "hides pending and suspended firms" do
      create(:firm, category:, status: :pending)
      create(:firm, category:, status: :suspended)

      get "/api/v1/firms"

      expect(json["data"]).to be_empty
    end
  end

  describe "PATCH /api/v1/firms/:id" do
    let(:firm) { create(:firm, :pending, owner:, category:) }

    it "lets super admins approve a firm" do
      patch "/api/v1/firms/#{firm.id}", params: { firm: { status: "active" } },
                                        headers: auth_headers(super_admin), as: :json

      expect(response).to have_http_status(:ok)
      expect(firm.reload).to be_active
    end

    it "forbids another firm admin from editing it" do
      other_owner = create(:user, :firm_admin)
      firm.update!(status: :active)

      patch "/api/v1/firms/#{firm.id}", params: { firm: { name: "Hacked" } },
                                        headers: auth_headers(other_owner), as: :json

      expect(response).to have_http_status(:forbidden)
      expect(firm.reload.name).not_to eq("Hacked")
    end

    it "keeps an unsubscribed owner's edit of an active firm published" do
      firm.update!(status: :active)
      owner.subscriptions.update_all(ends_at: 1.minute.ago)

      patch "/api/v1/firms/#{firm.id}", params: { firm: { phone: "01099999999" } },
                                        headers: auth_headers(owner), as: :json

      expect(response).to have_http_status(:ok)
      expect(json.dig("data", "status")).to eq("active")
      expect(firm.reload).to be_active
      expect(firm.phone).to eq("01099999999")
    end

    it "keeps a subscribed owner's edit of an active firm live (they publish directly)" do
      firm.update!(status: :active)

      patch "/api/v1/firms/#{firm.id}", params: { firm: { phone: "01099999999" } },
                                        headers: auth_headers(owner), as: :json

      expect(firm.reload).to be_active
      expect(firm.phone).to eq("01099999999")
    end

    it "treats the same number typed another way as no change (no review)" do
      firm.update!(status: :active, phone: "01012345678")
      owner.subscriptions.update_all(ends_at: 1.minute.ago)

      patch "/api/v1/firms/#{firm.id}", params: { firm: { phone: "0020 101 234 5678" } },
                                        headers: auth_headers(owner), as: :json

      expect(response).to have_http_status(:ok)
      expect(firm.reload).to be_active
      expect(firm.phone).to eq("01012345678")
    end

    it "keeps an active firm active when the owner saves without changes" do
      firm.update!(status: :active)

      patch "/api/v1/firms/#{firm.id}", params: { firm: { name: firm.name } },
                                        headers: auth_headers(owner), as: :json

      expect(firm.reload).to be_active
    end

    it "keeps a suspended firm suspended when its owner edits it" do
      firm.update!(status: :suspended)

      patch "/api/v1/firms/#{firm.id}", params: { firm: { name: "New name" } },
                                        headers: auth_headers(owner), as: :json

      expect(firm.reload).to be_suspended
    end

    it "keeps the status when the super admin edits an active firm" do
      firm.update!(status: :active)

      patch "/api/v1/firms/#{firm.id}", params: { firm: { name: "Fixed typo" } },
                                        headers: auth_headers(super_admin), as: :json

      expect(firm.reload).to be_active
    end

    it "updates Facebook while preserving WhatsApp" do
      firm.update!(whatsapp: "01099999999")

      patch "/api/v1/firms/#{firm.id}", params: { firm: { facebook_url: "https://www.facebook.com/example" } },
                                        headers: auth_headers(owner), as: :json

      expect(response).to have_http_status(:ok)
      expect(firm.reload).to have_attributes(whatsapp: "01099999999", facebook_url: "https://www.facebook.com/example")
      expect(json.dig("data", "facebook_url")).to eq("https://www.facebook.com/example")
    end
  end

  describe "permissions in the response (can)" do
    let!(:firm) { create(:firm, owner:, category:) }

    def can_for(headers = {})
      get "/api/v1/firms/#{firm.id}", headers: headers
      json.dig("data", "can")
    end

    it "tells each viewer what they may do" do
      expect(can_for).to eq("update" => false, "destroy" => false, "moderate" => false, "review" => false, "favorite" => false)
      expect(can_for(auth_headers(create(:user)))).to eq("update" => false, "destroy" => false, "moderate" => false, "review" => false, "favorite" => true)
      expect(can_for(auth_headers(owner))).to eq("update" => true, "destroy" => true, "moderate" => false, "review" => false, "favorite" => true)
      expect(can_for(auth_headers(create(:user, :admin)))).to eq("update" => false, "destroy" => false, "moderate" => false, "review" => true, "favorite" => true)
      expect(can_for(auth_headers(super_admin))).to eq("update" => true, "destroy" => true, "moderate" => true, "review" => true, "favorite" => true)
    end

    it "is included in lists too" do
      get "/api/v1/firms", headers: auth_headers(owner)

      expect(json["data"].first["can"]).to include("update" => true)
    end
  end
end
