require "rails_helper"
require "rake"

RSpec.describe "firms:parse_working_hours" do
  before(:all) do
    Rails.application.load_tasks if Rake::Task.tasks.none? { _1.name == "firms:parse_working_hours" }
  end

  def output_of(apply: false)
    ENV["APPLY"] = "1" if apply
    task = Rake::Task["firms:parse_working_hours"]
    task.reenable
    capture = StringIO.new
    $stdout = capture
    task.invoke
    capture.string
  ensure
    $stdout = STDOUT
    ENV.delete("APPLY")
  end

  let!(:clear) { create(:firm, name: "واضح", working_hours: "من ١٠ إلى ١٠ ما عدا الجمعة") }
  let!(:round_the_clock) { create(:firm, name: "صيدلية", working_hours: "٢٤ ساعة") }
  let!(:unclear) { create(:firm, name: "مش واضح", working_hours: "حسب الموسم") }
  let!(:done) { create(:firm, working_hours: "من ٩ إلى ٥").tap { _1.hours.create!(day_of_week: 0, opens_minute: 1, closes_minute: 2) } }

  it "only reports on a dry run" do
    text = output_of

    expect(text).to include("Would migrate 2 firm(s).", "Could not read 1 firm(s)", "##{unclear.id}  مش واضح", "Dry run")
    expect(FirmHour.where.not(firm: done)).to be_empty
    expect(round_the_clock.reload.open_24h).to be(false)
  end

  it "writes the hours with APPLY=1, skips firms that have them, and is safe to run again" do
    expect(output_of(apply: true)).to include("Migrated 2 firm(s).")

    expect(clear.hours.reload.map { [ _1.day_of_week, _1.closed ] }.last).to eq([ 6, true ])
    expect(clear.hours.size).to eq(7)
    expect(round_the_clock.reload.open_24h).to be(true)
    expect(done.hours.reload.size).to eq(1)
    expect(clear.reload.working_hours).to eq("من ١٠ إلى ١٠ ما عدا الجمعة")

    expect(output_of(apply: true)).to include("Migrated 0 firm(s).", "Could not read 1 firm(s)")
  end
end
