require "rails_helper"

RSpec.describe "Admin CRUD", type: :request do
  let!(:admin) { sign_in_admin }

  it "creates a category and shows validation errors" do
    post "/admin/categories", params: { category: { name: "صيدليات", position: 1, active: "1" } }
    expect(response).to redirect_to("/admin/categories")
    expect(Category.last.name).to eq("صيدليات")

    post "/admin/categories", params: { category: { name: "" } }
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "uploads, shows and removes a category icon image" do
    post "/admin/categories", params: {
      category: { name: "مساجد", position: 1, active: "1", icon_image: fixture_file_upload("receipt.png", "image/png") }
    }
    category = Category.find_by!(name: "مساجد")
    expect(category.icon_image).to be_attached

    get "/admin/categories"
    expect(response.body).to include("cat-icon")
    get "/admin/categories/#{category.id}/edit"
    expect(response.body).to include("remove_icon_image")

    patch "/admin/categories/#{category.id}", params: { category: { name: "مساجد", remove_icon_image: "1" } }
    expect(response).to redirect_to("/admin/categories")
    expect(category.reload.icon_image).not_to be_attached
  end

  it "rejects an icon that is not an image" do
    post "/admin/categories", params: {
      category: { name: "مساجد", position: 1, icon_image: fixture_file_upload("receipt.txt", "text/plain") }
    }
    expect(response).to have_http_status(:unprocessable_content)
    expect(Category.exists?(name: "مساجد")).to be(false)
  end

  it "does not delete a category that has firms" do
    firm = create(:firm)

    delete "/admin/categories/#{firm.category_id}"

    expect(Category.exists?(firm.category_id)).to be(true)
    expect(flash[:alert]).to be_present
  end

  it "creates a plan with the price in EGP" do
    post "/admin/subscription_plans", params: {
      subscription_plan: { name: "شهري", price: "150.50", duration_days: 30, max_firms: 1, active: "1" }
    }

    expect(SubscriptionPlan.last.price_cents).to eq(15_050)
  end

  it "approves and suspends a firm" do
    firm = create(:firm, :pending)

    patch "/admin/firms/#{firm.id}/approve"
    expect(firm.reload).to be_active

    patch "/admin/firms/#{firm.id}/suspend"
    expect(firm.reload).to be_suspended
  end

  it "promotes the owner when an admin creates an active firm" do
    owner = create(:user)

    post "/admin/firms", params: {
      firm: { name: "نشاط جديد", category_id: create(:category).id, owner_id: owner.id, status: "active" }
    }

    expect(response).to be_redirect
    expect(Firm.order(:id).last).to be_active
    expect(owner.reload).to be_firm_admin
  end

  it "does not promote the owner when an admin creates a pending firm" do
    owner = create(:user)

    post "/admin/firms", params: {
      firm: { name: "نشاط قيد المراجعة", category_id: create(:category).id, owner_id: owner.id, status: "pending" }
    }

    expect(response).to be_redirect
    expect(Firm.order(:id).last).to be_pending
    expect(owner.reload).to be_user
  end

  it "rejects a deleted owner when an admin creates a firm" do
    owner = create(:user)
    owner.destroy!

    post "/admin/firms", params: {
      firm: { name: "نشاط بحساب محذوف", category_id: create(:category).id, owner_id: owner.id, status: "active" }
    }

    expect(response).to have_http_status(:unprocessable_content)
    expect(Firm.exists?(name: "نشاط بحساب محذوف")).to be(false)
    expect(owner.reload).to be_user
  end

  it "preserves an elevated role when an admin creates an active firm" do
    [ :admin, :super_admin ].each do |role|
      owner = create(:user, role)

      post "/admin/firms", params: {
        firm: { name: "نشاط #{role}", category_id: create(:category).id, owner_id: owner.id, status: "active" }
      }

      expect(response).to be_redirect
      expect(owner.reload.role).to eq(role.to_s)
    end
  end

  it "promotes a regular user when an admin activates a firm from its edit form" do
    owner = create(:user)
    firm = create(:firm, :pending, owner:)

    patch "/admin/firms/#{firm.id}", params: { firm: { status: "active" } }

    expect(response).to be_redirect
    expect(firm.reload).to be_active
    expect(owner.reload).to be_firm_admin
  end

  it "promotes a regular user assigned through the firm edit form" do
    owner = create(:user)
    firm = create(:firm, :pending)

    patch "/admin/firms/#{firm.id}", params: { firm: { owner_id: owner.id } }

    expect(response).to be_redirect
    expect(firm.reload.owner).to eq(owner)
    expect(owner.reload).to be_firm_admin
  end

  it "rejects assigning a deleted owner through the firm edit form" do
    owner = create(:user)
    owner.destroy!
    firm = create(:firm)
    original_owner_id = firm.owner_id

    patch "/admin/firms/#{firm.id}", params: { firm: { owner_id: owner.id } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(firm.reload.owner_id).to eq(original_owner_id)
    expect(owner.reload).to be_user
  end

  it "allows an unrelated edit to preserve an existing deleted owner" do
    owner = create(:user)
    owner.destroy!
    firm = create(:firm, owner:)

    patch "/admin/firms/#{firm.id}", params: { firm: { name: "تعديل مع مالك محذوف" } }

    expect(response).to be_redirect
    expect(firm.reload.owner_id).to eq(owner.id)
    expect(owner.reload).to be_user
    expect(owner).to be_deleted
  end

  it "rolls back firm activation from the edit form if owner promotion fails" do
    owner = create(:user)
    firm = create(:firm, :pending, owner:)
    allow(Firms::PromoteOwner).to receive(:call).and_raise(ActiveRecord::RecordInvalid.new(owner))

    patch "/admin/firms/#{firm.id}", params: { firm: { status: "active" } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(firm.reload).to be_pending
    expect(owner.reload).to be_user
  end

  it "rolls back active firm creation if owner promotion fails" do
    owner = create(:user)
    allow(Firms::PromoteOwner).to receive(:call).and_raise(ActiveRecord::RecordInvalid.new(owner))

    post "/admin/firms", params: {
      firm: { name: "نشاط جديد", category_id: create(:category).id, owner_id: owner.id, status: "active" }
    }

    expect(response).to have_http_status(:unprocessable_content)
    expect(Firm.exists?(name: "نشاط جديد")).to be(false)
    expect(owner.reload).to be_user
  end

  it "publishes an article as the signed-in admin" do
    post "/admin/articles", params: { article: { title: "خبر", body: "نص", kind: "news", published_at: Time.current } }

    expect(Article.last.author).to eq(admin)
  end

  it "updates a user's role and keeps the password when left blank" do
    user = create(:user, password: "password123")

    patch "/admin/users/#{user.id}", params: { user: { role: "firm_admin", password: "" } }

    expect(user.reload).to be_firm_admin
    expect(user.authenticate("password123")).to be_truthy
  end

  it "prevents an admin from removing their own super admin role" do
    patch "/admin/users/#{admin.id}", params: { user: { role: "user" } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(admin.reload).to be_super_admin
  end
end
