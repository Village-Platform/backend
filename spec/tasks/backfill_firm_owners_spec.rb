require "rails_helper"
require "rake"

RSpec.describe "firms:backfill_owners" do
  include_context "firm owner backfill"

  before(:all) do
    Rails.application.load_tasks if Rake::Task.tasks.none? { _1.name == "firms:backfill_owners" }
  end

  def output_of(owner_id:, apply: false)
    ENV["OWNER_ID"] = owner_id.to_s
    ENV["APPLY"] = "1" if apply
    task = Rake::Task["firms:backfill_owners"]
    task.reenable
    capture = StringIO.new
    $stdout = capture
    task.invoke
    capture.string
  ensure
    $stdout = STDOUT
    ENV.delete("OWNER_ID")
    ENV.delete("APPLY")
  end

  it "only reports on a dry run" do
    text = output_of(owner_id: system.id)

    expect(text).to include("##{to_buyer.id}  صيدلية أحمد  ->  user ##{buyer.id} أحمد  (user -> firm_admin)",
                            "##{to_firm_admin.id}  مخبز منى  ->  user ##{firm_admin.id} منى",
                            "Would reassign 2 firm(s)", "Skipped 1 firm(s) whose number matches more than one user",
                            "##{ambiguous.id}  رقم لاتنين  ->  users ##{twins.first.id}, ##{twins.last.id}",
                            "2 firm(s) match no user", "Dry run")
    expect(text).not_to include("مخبز منى  ->  user ##{firm_admin.id} منى  (user")
    expect(to_buyer.reload.owner).to eq(system)
    expect(buyer.reload).to be_user
  end

  it "reassigns with APPLY=1, and finds nothing more on a second run" do
    expect(output_of(owner_id: system.id, apply: true)).to include("Reassigned 2 firm(s)")

    expect(to_buyer.reload.owner).to eq(buyer)
    expect(buyer.reload).to be_firm_admin
    expect(owned.reload.owner).to eq(real_owner)
    expect(output_of(owner_id: system.id, apply: true)).to include("Reassigned 0 firm(s)")
  end

  it "refuses an account that is not staff" do
    expect { output_of(owner_id: real_owner.id, apply: true) }.to raise_error(SystemExit)
    expect(owned.reload.owner).to eq(real_owner)
  end
end
