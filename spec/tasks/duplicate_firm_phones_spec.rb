require "rails_helper"
require "rake"

RSpec.describe "firms:duplicate_phones" do
  before(:all) do
    Rails.application.load_tasks if Rake::Task.tasks.none? { _1.name == "firms:duplicate_phones" }
  end

  def output
    task = Rake::Task["firms:duplicate_phones"]
    task.reenable
    capture = StringIO.new
    $stdout = capture
    task.invoke
    capture.string
  ensure
    $stdout = STDOUT
  end

  it "lists the firms sharing a number, and nothing else" do
    first = create(:firm, name: "صيدلية النور", phone: "01012345678")
    # Saved before phones were normalized, so neither the validation nor the index saw it.
    second = create(:firm, :pending, name: "صيدلية النور ٢").tap { Firm.where(id: _1.id).update_all([ "phone = ?", "+201012345678" ]) }
    create(:firm, name: "نشاط سليم", phone: "01077777777")

    text = output

    expect(text).to include("01012345678  (2 firms)", "##{first.id}  صيدلية النور  [active]",
                            "##{second.id}  صيدلية النور ٢  [pending]", "1 duplicated number(s)")
    expect(text).not_to include("نشاط سليم")
  end

  it "says so when there are none" do
    create(:firm, phone: "01012345678")

    expect(output).to include("No duplicate firm phones.")
  end
end
