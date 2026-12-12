require "rails_helper"

RSpec.describe Firms::OpeningHours do
  # 2026-12-05 is a Saturday (day 0); the app's zone is Cairo (UTC+2 in December).
  def cairo(day, hour, min = 0) = Time.find_zone("Africa/Cairo").local(2026, 12, 5 + day, hour, min)

  def firm_with(*ranges, **attributes)
    create(:firm, **attributes).tap do |firm|
      ranges.each { |day, opens, closes| firm.hours.create!(day_of_week: day, opens_minute: opens, closes_minute: closes) }
    end
  end

  def status(firm, at) = described_class.status(firm.reload, at:)

  def h(hour, min = 0) = (hour * 60) + min

  describe "a normal day" do
    let(:firm) { firm_with(*(0..6).map { |day| [ day, h(10), h(22) ] }) }

    it "is open inside the range and says when it closes" do
      expect(status(firm, cairo(0, 13))).to have_attributes(open: true, text: "مفتوح · يقفل ١٠ بالليل")
    end

    it "is closed before opening and says it opens later today" do
      expect(status(firm, cairo(0, 8))).to have_attributes(open: false, text: "مقفول · يفتح ١٠ الصبح")
    end

    it "is closed at the closing minute and says it opens tomorrow" do
      expect(status(firm, cairo(0, 22))).to have_attributes(open: false, text: "مقفول · يفتح بكرة ١٠ الصبح")
    end
  end

  describe "a closed day" do
    # Open every day but Friday (day 6).
    let(:firm) do
      firm_with(*(0..5).map { |day| [ day, h(17), h(23) ] }).tap { |f| f.hours.create!(day_of_week: 6, closed: true) }
    end

    it "stays closed all Friday and points to Saturday" do
      expect(status(firm, cairo(6, 18))).to have_attributes(open: false, text: "مقفول · يفتح بكرة ٥ العصر")
    end

    it "names the day when the next opening is further away" do
      only_monday = firm_with([ 2, h(9), h(13) ])

      expect(status(only_monday, cairo(0, 12))).to have_attributes(open: false, text: "مقفول · يفتح الاتنين ٩ الصبح")
    end
  end

  describe "a range past midnight" do
    it "15:00–00:00 is open in the evening and closes at midnight" do
      firm = firm_with([ 0, h(15), 0 ])

      expect(status(firm, cairo(0, 23, 30))).to have_attributes(open: true, text: "مفتوح · يقفل ١٢ بالليل")
      expect(status(firm, cairo(1, 0, 10)).open).to be(false)
    end

    it "18:00–02:00 stays open after midnight, on the next calendar day" do
      firm = firm_with([ 0, h(18), h(2) ])

      expect(status(firm, cairo(0, 20))).to have_attributes(open: true, text: "مفتوح · يقفل ٢ بالليل")
      expect(status(firm, cairo(1, 1, 30))).to have_attributes(open: true, text: "مفتوح · يقفل ٢ بالليل")
      expect(status(firm, cairo(1, 2)).open).to be(false)
    end

    it "carries Friday night into Saturday morning across the week boundary" do
      firm = firm_with([ 6, h(20), h(3) ])

      expect(status(firm, cairo(7, 1)).open).to be(true)
    end
  end

  it "is open around the clock for a 24-hour firm" do
    firm = firm_with(open_24h: true)

    expect(status(firm, cairo(3, 4))).to have_attributes(open: true, text: "مفتوح ٢٤ ساعة")
  end

  it "is unknown without structured hours" do
    expect(status(firm_with, cairo(0, 12))).to have_attributes(open: nil, text: nil)
  end

  it "shows the note instead of the line, keeping the open state" do
    firm = firm_with([ 0, h(10), h(14) ], hours_note: "بالحجز المسبق")
    expect(status(firm, cairo(0, 11))).to have_attributes(open: true, text: "بالحجز المسبق")

    unknown = firm_with(hours_note: "بالحجز المسبق")
    expect(status(unknown, cairo(0, 11))).to have_attributes(open: nil, text: "بالحجز المسبق")
  end

  it "handles split shifts" do
    firm = firm_with([ 0, h(9), h(13) ], [ 0, h(17), h(22) ])

    expect(status(firm, cairo(0, 15))).to have_attributes(open: false, text: "مقفول · يفتح ٥ العصر")
    expect(status(firm, cairo(0, 18))).to have_attributes(open: true, text: "مفتوح · يقفل ١٠ بالليل")
  end

  it "reads the moment in Cairo time whatever zone it is given in" do
    firm = firm_with([ 0, h(10), h(22) ])
    # 21:30 UTC on Saturday is 23:30 in Cairo: closed. 07:30 UTC is 09:30 in Cairo: not yet open.
    expect(status(firm, Time.utc(2026, 12, 5, 21, 30)).open).to be(false)
    expect(status(firm, Time.utc(2026, 12, 5, 7, 30)).open).to be(false)
    expect(status(firm, Time.utc(2026, 12, 5, 8, 30)).open).to be(true)
  end

  it "says times the Egyptian way, with Arabic digits" do
    expect([ 0, h(1), h(9, 30), h(12), h(13), h(15), h(17, 45), h(21) ].map { described_class.clock(_1) })
      .to eq([ "١٢ بالليل", "١ بالليل", "٩:٣٠ الصبح", "١٢ الضهر", "١ الضهر", "٣ العصر", "٥:٤٥ العصر", "٩ بالليل" ])
  end

  describe "Firm.open_now (the same rule in SQL)" do
    it "agrees with the status at every hour of a week" do
      firms = [
        firm_with(*(0..6).map { |day| [ day, h(10), h(22) ] }),
        firm_with([ 0, h(18), h(2) ], [ 6, h(20), h(3) ]),
        firm_with([ 0, h(15), 0 ]),
        firm_with([ 1, h(9), h(13) ], [ 1, h(17), h(22) ]),
        firm_with(open_24h: true),
        firm_with
      ]

      (0..7).each do |day|
        (0..23).each do |hour|
          at = cairo(day, hour, 15)
          expected = firms.select { status(_1, at).open }.map(&:id)
          expect(Firm.where(id: firms).open_now(at).ids).to match_array(expected), "at #{at}"
        end
      end
    end
  end
end
