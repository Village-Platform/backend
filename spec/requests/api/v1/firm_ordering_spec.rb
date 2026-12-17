require "rails_helper"

# Food ordering through DorfSys (#263): the firm JSON's `ordering` and GET /api/v1/firms/:id/menu.
# DorfSys is FakeDorfsys (spec/support/fake_dorfsys.rb).
RSpec.describe "Firm ordering through DorfSys", type: :request do
  let(:dorfsys) { Dorfsys.client }
  let!(:firm) { create(:firm, name: "مطعم أبو علي", dorfsys_slug: "abu-ali") }

  def flag_on = create(:feature_flag, key: "food_ordering", enabled: true)

  def ordering_of(firm_id)
    get "/api/v1/firms/#{firm_id}"
    json["data"]["ordering"]
  end

  describe "firm JSON `ordering`" do
    before { dorfsys.add_restaurant(slug: "abu-ali", open_now: true, accepting_orders: true) }

    it "is off while the food_ordering flag is off, and DorfSys isn't asked" do
      expect(ordering_of(firm.id)).to eq("available" => false, "open_now" => nil)
      expect(dorfsys.requests).to be_empty
    end

    context "with the flag on" do
      before { flag_on }

      it "is available when the firm is linked and DorfSys is accepting orders" do
        expect(ordering_of(firm.id)).to eq("available" => true, "open_now" => true)
      end

      it "is not available while the restaurant is closed, and says so" do
        dorfsys.add_restaurant(slug: "abu-ali", open_now: false, accepting_orders: false)

        expect(ordering_of(firm.id)).to eq("available" => false, "open_now" => false)
      end

      it "is off for a firm that isn't linked, without asking DorfSys" do
        other = create(:firm, dorfsys_slug: nil)

        expect(ordering_of(other.id)).to eq("available" => false, "open_now" => nil)
        expect(dorfsys.requests).to be_empty
      end

      it "is off when DorfSys no longer lists the restaurant" do
        dorfsys.remove_restaurant("abu-ali")

        expect(ordering_of(firm.id)).to eq("available" => false, "open_now" => nil)
      end

      it "is off for a firm that isn't visible, even to its owner" do
        pending_firm = create(:firm, :pending, dorfsys_slug: "pending-place")
        dorfsys.add_restaurant(slug: "pending-place")

        get "/api/v1/firms/#{pending_firm.id}", headers: auth_headers(pending_firm.owner)

        expect(json["data"]["ordering"]).to eq("available" => false, "open_now" => nil)
      end

      it "is off when DorfSys is down, and the firm list still answers" do
        dorfsys.go_down!

        get "/api/v1/firms"

        expect(response).to have_http_status(:ok)
        expect(json["data"].map { _1["ordering"] }).to all(eq("available" => false, "open_now" => nil))
      end

      it "reads the flag once and asks DorfSys once for a whole list" do
        3.times { |i| create(:firm, dorfsys_slug: "place-#{i}").tap { dorfsys.add_restaurant(slug: "place-#{i}") } }
        flag_queries = 0
        counter = ->(*, payload) { flag_queries += 1 if payload[:sql].include?("feature_flags") }

        ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get "/api/v1/firms" }

        expect(json["data"].count { _1["ordering"]["available"] }).to eq(4)
        expect(flag_queries).to eq(1)
        expect(dorfsys.requests).to eq([ [ :restaurants ] ])
      end

      context "with a real cache" do
        before { allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new) }

        it "caches DorfSys's list for 60 seconds" do
          2.times { ordering_of(firm.id) }
          expect(dorfsys.requests).to eq([ [ :restaurants ] ])

          travel 61.seconds do
            ordering_of(firm.id)
          end
          expect(dorfsys.requests).to eq([ [ :restaurants ], [ :restaurants ] ])
        end

        it "caches a failure as nothing orderable, so requests don't keep waiting on DorfSys" do
          dorfsys.fail_next_with(Dorfsys::Unavailable.new("timeout"))

          expect(ordering_of(firm.id)["available"]).to be(false)
          expect(ordering_of(firm.id)["available"]).to be(false)
          expect(dorfsys.requests.size).to eq(1)
        end
      end
    end
  end

  describe "GET /api/v1/firms/:id/menu" do
    before do
      flag_on
      dorfsys.add_restaurant(slug: "abu-ali", accepting_orders: true, delivery_fee_cents: 1500)
    end

    it "serves the menu with sizes, extras and the restaurant's fees, to a guest" do
      get "/api/v1/firms/#{firm.id}/menu"

      expect(response).to have_http_status(:ok)
      menu = json["data"]
      expect(menu).to include("firm_id" => firm.id, "open_now" => true, "accepting_orders" => true,
                              "delivery_fee_cents" => 1500, "service_fee_cents" => 0)
      shawarma = menu["categories"].first["items"].find { _1["id"] == 41 }
      expect(shawarma["variants"]).to include("id" => 6, "name" => "Regular", "name_ar" => "عادي", "price_cents" => 4500, "is_available" => true)
      expect(shawarma["option_groups"].first).to include("required" => false, "max_choices" => 3)
      expect(shawarma["option_groups"].first["options"].first).to eq("id" => 90, "name" => "جبنة", "price_delta_cents" => 500, "is_available" => true)
      expect(response.headers["Cache-Control"]).to include("max-age=60", "private")
    end

    it "serves it to a signed-in user too" do
      get "/api/v1/firms/#{firm.id}/menu", headers: auth_headers(create(:user))

      expect(response).to have_http_status(:ok)
    end

    it "includes unavailable items, sizes and extras, marked for the app to grey out" do
      get "/api/v1/firms/#{firm.id}/menu"

      items = json["data"]["categories"].first["items"].index_by { _1["id"] }
      expect(items[42]).to include("name" => "طعمية", "is_available" => false, "photo_url" => "https://cdn.dorfsys.test/taameya.jpg")
      expect(items[41]["variants"].find { _1["id"] == 7 }["is_available"]).to be(false)
      expect(items[41]["option_groups"].first["options"].find { _1["id"] == 91 }["is_available"]).to be(false)
    end

    it "treats a size or extra without is_available as available, as DorfSys sends them" do
      menu = FakeDorfsys.sample_menu("abu-ali")
      shawarma = menu["categories"].first["items"].find { _1["id"] == 41 }
      shawarma["variants"].each { _1.delete("is_available") }
      shawarma["option_groups"].first["options"].each { _1.delete("is_available") }
      dorfsys.add_restaurant(slug: "abu-ali", menu:)

      get "/api/v1/firms/#{firm.id}/menu"

      served = json["data"]["categories"].first["items"].find { _1["id"] == 41 }
      expect(served["variants"].pluck("is_available")).to all(be(true))
      expect(served["option_groups"].first["options"].pluck("is_available")).to all(be(true))
    end

    it "passes on only the contract's fields" do
      menu = FakeDorfsys.sample_menu("abu-ali")
      menu["categories"].first["items"].first.merge!("cost_cents" => 900)
      menu["categories"].first["internal_note"] = "staff only"
      dorfsys.add_restaurant(slug: "abu-ali", menu:)

      get "/api/v1/firms/#{firm.id}/menu"

      expect(response.body).not_to include("cost_cents", "internal_note", "restaurant_slug")
    end

    it "serves the menu of a listed restaurant that is closed, saying it can't take orders" do
      dorfsys.add_restaurant(slug: "abu-ali", open_now: false, accepting_orders: false)

      get "/api/v1/firms/#{firm.id}/menu"

      expect(response).to have_http_status(:ok)
      expect(json["data"]).to include("open_now" => false, "accepting_orders" => false)
    end

    it "answers 304 to a repeat with the same etag" do
      get "/api/v1/firms/#{firm.id}/menu"
      etag = response.headers["ETag"]

      get "/api/v1/firms/#{firm.id}/menu", headers: { "If-None-Match" => etag }

      expect(response).to have_http_status(:not_modified)
    end

    it "answers 404 for a firm that isn't linked" do
      get "/api/v1/firms/#{create(:firm).id}/menu"

      expect(response).to have_http_status(:not_found)
      expect(json["error"]["code"]).to eq("not_found")
    end

    it "answers 404 while the flag is off" do
      FeatureFlag.find_by!(key: "food_ordering").update!(enabled: false)

      get "/api/v1/firms/#{firm.id}/menu"

      expect(response).to have_http_status(:not_found)
    end

    it "answers 404 when DorfSys no longer lists the restaurant" do
      dorfsys.remove_restaurant("abu-ali")

      get "/api/v1/firms/#{firm.id}/menu"

      expect(response).to have_http_status(:not_found)
    end

    it "answers 404 for a firm that isn't visible" do
      firm.update!(status: :suspended)

      get "/api/v1/firms/#{firm.id}/menu", headers: auth_headers(firm.owner)

      expect(response).to have_http_status(:not_found)
    end

    it "answers 503 ordering_unavailable when the menu can't be read" do
      dorfsys.fail_next_with(Dorfsys::Unavailable.new("timeout"), on: :menu)

      get "/api/v1/firms/#{firm.id}/menu"

      expect(response).to have_http_status(:service_unavailable)
      expect(json["error"]).to include("code" => "ordering_unavailable", "message" => I18n.t("errors.api.ordering_unavailable"))
    end

    it "answers 503 when DorfSys refuses our key" do
      dorfsys.fail_next_with(Dorfsys::AuthError.new("revoked"), on: :menu)

      get "/api/v1/firms/#{firm.id}/menu"

      expect(response).to have_http_status(:service_unavailable)
    end

    it "caches the menu for 60 seconds" do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)

      2.times { get "/api/v1/firms/#{firm.id}/menu" }

      expect(dorfsys.requests.count { _1.first == :menu }).to eq(1)
    end
  end
end
