require "rails_helper"

RSpec.describe Firms::AdminUpdate do
  let(:owner) { create(:user) }
  let(:firm) { create(:firm, owner:, status: :pending) }

  it "notifies the owner when the save makes the firm active" do
    expect { described_class.call(firm:, attributes: { status: "active" }) }
      .to change { Notification.where(user: owner, kind: :firm_approved).count }.by(1)
  end

  it "does not notify when the status did not change to active" do
    expect { described_class.call(firm:, attributes: { name: "اسم جديد" }) }
      .not_to change { Notification.where(kind: :firm_approved).count }
  end
end
