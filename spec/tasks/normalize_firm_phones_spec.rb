require "rails_helper"
require "rake"

RSpec.describe "firms:normalize_phones" do
  before(:all) do
    Rails.application.load_tasks if Rake::Task.tasks.none? { _1.name == "firms:normalize_phones" }
  end

  def output_of(apply: false)
    ENV["APPLY"] = "1" if apply
    task = Rake::Task["firms:normalize_phones"]
    task.reenable
    capture = StringIO.new
    $stdout = capture
    task.invoke
    capture.string
  ensure
    $stdout = STDOUT
    ENV.delete("APPLY")
  end

  # Saved before Firm normalized phones. A SQL string, since update_columns and hash update_all
  # both go through the normalizer.
  def legacy_firm(phone, **attributes)
    create(:firm, **attributes).tap { Firm.unscoped.where(id: _1.id).update_all([ "phone = ?", phone ]) }
  end

  let!(:international) { legacy_firm("+201012345678") }
  let!(:deleted) { legacy_firm("0020 10 9999 8888").tap(&:destroy) }
  let!(:clean) { create(:firm, phone: "01055555555") }
  let!(:none) { legacy_firm(nil) }

  it "only reports on a dry run" do
    text = output_of

    expect(text).to include(%(##{international.id}  "+201012345678" -> "01012345678"), "Would rewrite 2 firm phone(s).", "Dry run")
    expect(international.reload.phone).to eq("+201012345678")
  end

  it "rewrites the phones with APPLY=1, deleted firms included, without sending firms to review" do
    updated_at = international.updated_at

    expect(output_of(apply: true)).to include("Rewrote 2 firm phone(s).")

    expect(international.reload).to have_attributes(phone: "01012345678", status: "active", updated_at:)
    expect(Firm.with_deleted.find(deleted.id).phone).to eq("01099998888")
    expect(clean.reload.phone).to eq("01055555555")
    expect(none.reload.phone).to be_nil
    expect(output_of(apply: true)).to include("Rewrote 0 firm phone(s).")
  end
end
