# Shared data for Firms::BackfillOwners specs (dashboard and rake task): firms imported under a
# staff account, and the users who registered with their numbers since.
RSpec.shared_context "firm owner backfill" do
  let!(:system) { create(:user, :super_admin, name: "حساب الإدارة") }

  let!(:buyer) { create(:user, name: "أحمد", phone: "01011112222") }
  let!(:to_buyer) { create(:firm, owner: system, name: "صيدلية أحمد", phone: "01011112222") }

  # Already a firm admin, and registered with the international spelling of the number.
  let!(:firm_admin) { create(:user, :firm_admin, name: "منى", phone: "+201033334444") }
  let!(:to_firm_admin) { create(:firm, owner: system, name: "مخبز منى", phone: "01033334444") }

  # Staff never receive firms; deleted users neither.
  let!(:staff) { create(:user, :admin, phone: "01055556666") }
  let!(:staff_number) { create(:firm, owner: system, name: "رقم موظف", phone: "01055556666") }
  let!(:gone) { create(:user, phone: "01099990000").tap { _1.update_columns(deleted_at: Time.current) } }
  let!(:gone_number) { create(:firm, owner: system, name: "رقم محذوف", phone: "01099990000") }

  # Two accounts with the same number once normalized: nobody gets the firm.
  let!(:twins) { [ create(:user, name: "توأم ١", phone: "01077778888"), create(:user, name: "توأم ٢", phone: "+201077778888") ] }
  let!(:ambiguous) { create(:firm, owner: system, name: "رقم لاتنين", phone: "01077778888") }

  # Left alone: a deleted firm of the system account, and a firm a real user already owns.
  let!(:other_buyer) { create(:user, phone: "01012121212") }
  let!(:deleted_firm) { create(:firm, owner: system, name: "نشاط محذوف", phone: "01012121212").tap(&:destroy) }
  let!(:real_owner) { create(:user, :subscribed) }
  let!(:owned) { create(:firm, owner: real_owner, name: "نشاط له صاحب", phone: "01012121212") }
end
