require "rails_helper"

RSpec.describe Firms::WorkingHoursParser do
  def ranges(text)
    result = described_class.parse(text)
    return result if result.nil? || result.open_24h

    result.rows.reject { _1[:closed] }.map { [ _1[:opens_minute], _1[:closes_minute] ] }.uniq
  end

  def closed_days(text) = described_class.parse(text).rows.select { _1[:closed] }.map { _1[:day_of_week] }

  def h(hour, min = 0) = (hour * 60) + min

  it "reads a bare range the way people mean it" do
    expect(ranges("من ٣ إلى ١٢")).to eq([ [ h(15), 0 ] ])
    expect(ranges("من 9 الى 11")).to eq([ [ h(9), h(23) ] ])
    expect(ranges("١٠ - ٥")).to eq([ [ h(10), h(17) ] ])
    expect(ranges("٨ لـ ٢")).to eq([ [ h(8), h(14) ] ])
  end

  it "uses the time of day when it is written" do
    expect(ranges("١٠ صباحاً إلى ١٠ مساءً")).to eq([ [ h(10), h(22) ] ])
    expect(ranges("يوميًا ٩ص - ١١م")).to eq([ [ h(9), h(23) ] ])
    expect(ranges("من ١ ظهرا حتى ٢ بالليل")).to eq([ [ h(13), h(2) ] ])
    expect(ranges("من ٤ العصر لـ ١٢ بالليل")).to eq([ [ h(16), 0 ] ])
  end

  it "reads minutes and a 24-hour clock" do
    expect(ranges("10:30 - 22:00")).to eq([ [ h(10, 30), h(22) ] ])
    expect(ranges("من ٨:٣٠ ص إلى ٤:٣٠ م")).to eq([ [ h(8, 30), h(16, 30) ] ])
  end

  it "reads split shifts" do
    expect(ranges("من ٩ إلى ١ ومن ٥ إلى ١٠")).to eq([ [ h(9), h(13) ], [ h(17), h(22) ] ])
  end

  it "reads days off" do
    expect(closed_days("من ١٠ إلى ١٠ ما عدا الجمعة")).to eq([ 6 ])
    expect(closed_days("٩ص - ٥م والجمعة اجازة")).to eq([ 6 ])
    expect(closed_days("من ٩ إلى ٣ ماعدا الجمعة والسبت")).to contain_exactly(6, 0)
  end

  it "reads around the clock" do
    expect(described_class.parse("٢٤ ساعة").open_24h).to be(true)
    expect(described_class.parse("مفتوح 24 ساعه").open_24h).to be(true)
    expect(described_class.parse("طول اليوم").open_24h).to be(true)
  end

  it "gives up on what it cannot be sure of" do
    expect(described_class.parse("")).to be_nil
    expect(described_class.parse("بالحجز المسبق")).to be_nil
    expect(described_class.parse("السبت إلى الخميس ٩-٥ والجمعة ١٠-٢")).to be_nil
    expect(described_class.parse("من ٩ إلى ٥ تقريباً")).to be_nil
    expect(described_class.parse("ساعات العمل حسب الموسم")).to be_nil
  end
end
