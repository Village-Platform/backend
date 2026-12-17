require "rails_helper"

# Linking firms to DorfSys restaurants on the dashboard (#263). DorfSys is FakeDorfsys.
RSpec.describe "Admin DorfSys links", type: :request do
  let(:dorfsys) { Dorfsys.client }
  let!(:firm) { create(:firm, name: "مطعم أبو علي") }

  before do
    dorfsys.add_restaurant(slug: "abu-ali", name_ar: "أبو علي")
    dorfsys.add_restaurant(slug: "el-nour", name_ar: "النور")
  end

  context "as a super admin" do
    before { sign_in_admin }

    it "offers the DorfSys restaurants on the firm page" do
      get "/admin/firms/#{firm.id}"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("الطلب من DorfSys", "أبو علي (abu-ali)", "النور (el-nour)")
      expect(response.body).to include("food_ordering</span> متوقفة")
    end

    it "links the firm to a restaurant DorfSys lists" do
      patch "/admin/firms/#{firm.id}/dorfsys_link", params: { dorfsys_slug: "abu-ali" }

      expect(response).to redirect_to("/admin/firms/#{firm.id}")
      expect(flash[:notice]).to include("أبو علي (abu-ali)")
      expect(firm.reload.dorfsys_slug).to eq("abu-ali")

      follow_redirect!
      expect(response.body).to include("يستقبل طلبات الآن", "إلغاء الربط")
    end

    it "refuses a slug DorfSys doesn't list" do
      patch "/admin/firms/#{firm.id}/dorfsys_link", params: { dorfsys_slug: "made-up" }

      expect(flash[:alert]).to eq("المطعم ده مش موجود في قائمة DorfSys.")
      expect(firm.reload.dorfsys_slug).to be_nil
    end

    it "refuses a restaurant already linked to another firm, and doesn't offer it" do
      other = create(:firm, name: "نشاط تاني", dorfsys_slug: "abu-ali")

      get "/admin/firms/#{firm.id}"
      expect(response.body).not_to include("أبو علي (abu-ali)")

      patch "/admin/firms/#{firm.id}/dorfsys_link", params: { dorfsys_slug: "abu-ali" }

      expect(flash[:alert]).to include("«#{other.name}»")
      expect(firm.reload.dorfsys_slug).to be_nil
    end

    it "lets a deleted firm's restaurant be linked again" do
      create(:firm, dorfsys_slug: "abu-ali").destroy

      patch "/admin/firms/#{firm.id}/dorfsys_link", params: { dorfsys_slug: "abu-ali" }

      expect(firm.reload.dorfsys_slug).to eq("abu-ali")
    end

    it "clears the link" do
      firm.update!(dorfsys_slug: "abu-ali")

      delete "/admin/firms/#{firm.id}/dorfsys_link"

      expect(response).to redirect_to("/admin/firms/#{firm.id}")
      expect(firm.reload.dorfsys_slug).to be_nil
    end

    it "still shows the firm page when DorfSys is down, and refuses to link" do
      dorfsys.go_down!

      get "/admin/firms/#{firm.id}"
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("تعذر الوصول إلى DorfSys")

      patch "/admin/firms/#{firm.id}/dorfsys_link", params: { dorfsys_slug: "abu-ali" }
      expect(flash[:alert]).to include("تعذر الوصول إلى DorfSys")
      expect(firm.reload.dorfsys_slug).to be_nil
    end

    it "says when DorfSys isn't configured" do
      Dorfsys.client = Dorfsys::Client.new(base_url: nil, partner_key: nil)

      get "/admin/firms/#{firm.id}"

      expect(response.body).to include("DorfSys مش متظبط")
    end

    it "lists the restaurants, the unlinked ones marked, and firms linked to a restaurant DorfSys dropped" do
      create(:firm, name: "النور الجديد", dorfsys_slug: "el-nour")
      create(:firm, name: "مطعم قديم", dorfsys_slug: "gone")

      get "/admin/firms"
      expect(response.body).to include("/admin/dorfsys_restaurants")

      get "/admin/dorfsys_restaurants"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("أبو علي", "غير مربوط", "النور الجديد", "أنشطة مربوطة بمطعم مش موجود", "مطعم قديم")
      expect(response.body.index("أبو علي")).to be < response.body.index("النور الجديد")
    end
  end

  context "as an admin (reviewer)" do
    before { sign_in_admin(create(:user, :admin, password: "password123")) }

    it "doesn't see the link card and can't link or clear" do
      firm.update!(dorfsys_slug: "el-nour")

      get "/admin/firms/#{firm.id}"
      expect(response.body).not_to include("الطلب من DorfSys")

      patch "/admin/firms/#{firm.id}/dorfsys_link", params: { dorfsys_slug: "abu-ali" }
      expect(flash[:alert]).to eq("هذا الإجراء لمدير النظام فقط.")

      delete "/admin/firms/#{firm.id}/dorfsys_link"
      expect(firm.reload.dorfsys_slug).to eq("el-nour")
    end

    it "can read the restaurants page" do
      get "/admin/dorfsys_restaurants"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("أبو علي")
    end
  end
end
