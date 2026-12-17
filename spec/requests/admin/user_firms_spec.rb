require "rails_helper"

RSpec.describe "Admin user firms", type: :request do
  let(:owner) { create(:user, :firm_admin) }
  let!(:firm) { create(:firm, owner:) }

  describe "without a session" do
    it "will not move a firm" do
      target = create(:user, :firm_admin)

      post "/admin/users/#{target.id}/firms", params: { firm_id: firm.id }

      expect(response).to redirect_to("/admin/login")
      expect(firm.reload.owner).to eq(owner)
    end
  end

  describe "signed in" do
    before { sign_in_admin }

    it "attaches an existing firm to the user" do
      target = create(:user)

      post "/admin/users/#{target.id}/firms", params: { firm_id: firm.id }

      expect(firm.reload.owner).to eq(target)
      expect(target.reload).to be_firm_admin
      expect(flash[:notice]).to be_present
    end

    it "moves a firm away to another owner" do
      target = create(:user, :firm_admin)

      delete "/admin/users/#{owner.id}/firms/#{firm.id}", params: { new_owner_id: target.id }

      expect(firm.reload.owner).to eq(target)
      expect(target.reload).to be_firm_admin
    end

    it "promotes a regular user selected as the new owner while reassigning" do
      target = create(:user)

      delete "/admin/users/#{owner.id}/firms/#{firm.id}", params: { new_owner_id: target.id }

      expect(firm.reload.owner).to eq(target)
      expect(target.reload).to be_firm_admin
    end

    it "promotes a regular user assigned to a pending firm" do
      pending_firm = create(:firm, :pending, owner:)
      target = create(:user)

      post "/admin/users/#{target.id}/firms", params: { firm_id: pending_firm.id }

      expect(pending_firm.reload).to be_pending
      expect(pending_firm.reload.owner).to eq(target)
      expect(target.reload).to be_firm_admin
    end

    # firms.owner_id is NOT NULL: a firm can never be ownerless, so "remove" has to say
    # where it goes rather than detach.
    it "refuses to leave a firm without an owner" do
      delete "/admin/users/#{owner.id}/firms/#{firm.id}"

      expect(firm.reload.owner).to eq(owner)
      expect(flash[:alert]).to be_present
    end

    it "refuses a missing owner" do
      delete "/admin/users/#{owner.id}/firms/#{firm.id}", params: { new_owner_id: "missing" }

      expect(firm.reload.owner).to eq(owner)
      expect(flash[:alert]).to be_present
    end

    it "refuses to assign a deleted user as owner" do
      deleted_user = create(:user)
      deleted_user.destroy!

      post "/admin/users/#{deleted_user.id}/firms", params: { firm_id: firm.id }

      expect(firm.reload.owner).to eq(owner)
      expect(deleted_user.reload).to be_user
      expect(deleted_user).to be_deleted
      expect(flash[:alert]).to be_present
    end

    it "rolls back reassignment if owner promotion fails" do
      target = create(:user)
      allow(Firms::PromoteOwner).to receive(:call).and_raise(ActiveRecord::RecordInvalid.new(target))

      post "/admin/users/#{target.id}/firms", params: { firm_id: firm.id }

      expect(response).to have_http_status(:unprocessable_content)
      expect(firm.reload.owner).to eq(owner)
      expect(target.reload).to be_user
    end

    it "only moves firms that belong to the user in the URL" do
      other_owner = create(:user, :firm_admin)
      target = create(:user, :firm_admin)

      delete "/admin/users/#{other_owner.id}/firms/#{firm.id}", params: { new_owner_id: target.id }

      expect(firm.reload.owner).to eq(owner)
    end

    # Visibility does not depend on the owner, so a reassignment never hides a firm.
    it "keeps the firm in the public listing when its owner changes" do
      unsubscribed = create(:user, :firm_admin)

      post "/admin/users/#{unsubscribed.id}/firms", params: { firm_id: firm.id }

      expect(firm.reload.owner).to eq(unsubscribed)
      expect(Firm.visible).to include(firm)
    end

    it "prefills the owner when creating a firm for this user" do
      get "/admin/firms/new", params: { owner_id: owner.id }

      selected = Nokogiri::HTML(response.body).at_css("select[name='firm[owner_id]'] option[selected]")
      expect(selected).to be_present
      expect(selected["value"]).to eq(owner.id.to_s)
    end

    it "allows a regular user to be selected as a new firm owner" do
      resident = create(:user)

      get "/admin/firms/new"

      option = Nokogiri::HTML(response.body).at_css("select[name='firm[owner_id]'] option[value='#{resident.id}']")
      expect(option).to be_present
    end

    it "offers regular users in the reassignment owner list" do
      resident = create(:user)

      get "/admin/users/#{owner.id}"

      option = Nokogiri::HTML(response.body).at_css("select[name='new_owner_id'] option[value='#{resident.id}']")
      expect(option).to be_present
    end

    it "attaches several firms in one action" do
      second = create(:firm, owner:)
      target = create(:user)

      post "/admin/users/#{target.id}/firms", params: { firm_ids: [ "", firm.id, second.id ] }

      expect([ firm, second ].map { _1.reload.owner }).to all(eq(target))
      expect(flash[:notice]).to include("2")
    end

    it "asks for a firm when none is picked" do
      post "/admin/users/#{owner.id}/firms", params: { firm_ids: [ "" ] }

      expect(flash[:alert]).to be_present
    end

    it "moves the checked firms to one new owner in one action" do
      second = create(:firm, owner:)
      kept = create(:firm, owner:)
      target = create(:user)

      patch "/admin/users/#{owner.id}/firms/transfer", params: { ids: [ firm.id, second.id ], new_owner_id: target.id }

      expect([ firm, second ].map { _1.reload.owner }).to all(eq(target))
      expect(kept.reload.owner).to eq(owner)
      expect(target.reload).to be_firm_admin
    end

    it "moves nothing when the new owner is refused" do
      second = create(:firm, owner:)
      deleted_user = create(:user)
      deleted_user.destroy!

      patch "/admin/users/#{owner.id}/firms/transfer", params: { ids: [ firm.id, second.id ], new_owner_id: deleted_user.id }

      expect([ firm, second ].map { _1.reload.owner }).to all(eq(owner))
      expect(flash[:alert]).to be_present
    end

    it "refuses a transfer with no firms checked or no owner picked" do
      target = create(:user)

      patch "/admin/users/#{owner.id}/firms/transfer", params: { ids: [], new_owner_id: target.id }
      expect(flash[:alert]).to be_present

      patch "/admin/users/#{owner.id}/firms/transfer", params: { ids: [ firm.id ] }
      expect(flash[:alert]).to be_present
      expect(firm.reload.owner).to eq(owner)
    end

    it "only transfers firms of the user in the URL" do
      stranger = create(:user, :firm_admin)
      target = create(:user)

      patch "/admin/users/#{stranger.id}/firms/transfer", params: { ids: [ firm.id ], new_owner_id: target.id }

      expect(firm.reload.owner).to eq(owner)
    end

    it "shows one transfer bar instead of a form per row, and a multiple attach picker" do
      get "/admin/users/#{owner.id}", params: { tab: "firms" }
      page = Nokogiri::HTML(response.body)

      expect(page.css("form#tab-firms-bulk select[name='new_owner_id']").size).to eq(1)
      expect(page.css("input[name='ids[]'][form='tab-firms-bulk']").map { _1["value"] }).to eq([ firm.id.to_s ])
      expect(page.at_css("select[name='firm_ids[]']")["multiple"]).to be_present
    end
  end
end
