require "rails_helper"
require Rails.root.join("db/migrate/20261212130000_add_unique_index_to_firms_phone")

RSpec.describe "Unique firm phone", type: :request do
  let(:category) { create(:category) }
  let(:owner) { create(:user, :subscribed) }
  let!(:taken) { create(:firm, name: "صيدلية النور", phone: "01012345678") }

  describe "API" do
    it "refuses a new firm with a number another firm has, however it is typed, with an Arabic message" do
      post "/api/v1/firms", params: { firm: { name: "صيدلية تانية", category_id: category.id, phone: "+20 10 1234 5678" } },
                            headers: auth_headers(owner), as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "code")).to eq("validation_failed")
      expect(json.dig("error", "details", "phone")).to eq([ "رقم الهاتف مسجّل لمنشأة أخرى. إذا كان هذا رقمك، تواصل مع الإدارة." ])
      expect(Firm.where(phone: "01012345678").count).to eq(1)
    end

    it "refuses moving an existing firm onto a taken number" do
      firm = create(:firm, owner:, category:, phone: "01099999999")

      patch "/api/v1/firms/#{firm.id}", params: { firm: { phone: "01012345678" } }, headers: auth_headers(owner), as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(firm.reload.phone).to eq("01099999999")
    end

    it "lets a firm keep its own number, and lets firms without a number be many" do
      create(:firm, phone: nil)
      create(:firm, phone: nil)
      firm = create(:firm, owner:, category:, phone: "01099999999")

      patch "/api/v1/firms/#{firm.id}", params: { firm: { name: "اسم جديد", phone: "01099999999" } },
                                        headers: auth_headers(owner), as: :json

      expect(response).to have_http_status(:ok)
    end

    it "frees the number of a deleted firm" do
      taken.destroy

      post "/api/v1/firms", params: { firm: { name: "صيدلية تانية", category_id: category.id, phone: "01012345678" } },
                            headers: auth_headers(owner), as: :json

      expect(response).to have_http_status(:created)
    end

    it "is backed by the database when two saves race past the validation" do
      firm = create(:firm, phone: "01099999999")

      expect { firm.update_columns(phone: "01012345678") }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end

  describe "dashboard" do
    before { sign_in_admin }

    it "shows the Arabic message on the form" do
      firm = create(:firm, phone: "01099999999")

      patch "/admin/firms/#{firm.id}", params: { firm: { phone: "01012345678" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("رقم الهاتف مسجّل لمنشأة أخرى")
      expect(firm.reload.phone).to eq("01099999999")
    end

    it "will not restore a deleted firm whose number another firm took since" do
      deleted = create(:firm, name: "مخبز قديم", phone: "01055555555")
      deleted.destroy
      create(:firm, phone: "01055555555")

      patch "/admin/firms/#{deleted.id}/restore"

      expect(response).to redirect_to("/admin/firms/#{deleted.id}")
      expect(flash[:alert]).to include("01055555555", "مسجّل لنشاط تاني")
      expect(Firm.with_deleted.find(deleted.id)).to be_deleted
    end
  end

  describe "the migration's check" do
    let(:migration) { AddUniqueIndexToFirmsPhone.new.tap { _1.verbose = false } }

    def check = migration.send(:check_phones_are_clean!)

    it "passes on clean data" do
      expect { check }.not_to raise_error
    end

    it "stops when phones are not normalized yet, without printing them" do
      Firm.where(id: taken.id).update_all([ "phone = ?", "+201012345678" ])

      expect { check }.to raise_error(RuntimeError, /1 firm phone\(s\) are not normalized yet/) { |e| expect(e.message).not_to include("1012345678") }
    end

    it "stops when live firms share a number, ignoring deleted ones" do
      ActiveRecord::Base.connection.remove_index :firms, name: AddUniqueIndexToFirmsPhone::INDEX # rolled back with the example
      create(:firm, phone: "01077777777").destroy
      create(:firm, phone: "01077777777")
      expect { check }.not_to raise_error

      create(:firm, phone: "01088888888").update_columns(phone: "01012345678") # past the validation
      expect { check }.to raise_error(RuntimeError, /1 phone number\(s\) are shared/)
    end
  end
end
