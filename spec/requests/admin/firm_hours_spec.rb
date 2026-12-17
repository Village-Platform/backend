require "rails_helper"

RSpec.describe "Admin firm hours", type: :request do
  let(:firm) { create(:firm, working_hours: "حسب الموسم") }

  before { sign_in_admin }

  def week(**days)
    FirmHour::DAYS.to_h { |day| [ day.to_s, days.fetch(day, {}) ] }
  end

  it "saves the week table, a day off, a split shift and the featured flag" do
    patch "/admin/firms/#{firm.id}", params: { firm: {
      featured: "1", hours_note: "",
      week: week(0 => { opens_at_1: "09:00", closes_at_1: "13:00", opens_at_2: "17:00", closes_at_2: "00:00" },
                 6 => { closed: "1", opens_at_1: "10:00" })
    } }

    expect(response).to redirect_to("/admin/firms/#{firm.id}")
    firm.reload
    expect(firm.featured).to be(true)
    expect(firm.hours.map { [ _1.day_of_week, _1.closed, _1.opens_at, _1.closes_at ] })
      .to eq([ [ 0, false, "09:00", "13:00" ], [ 0, false, "17:00", "00:00" ], [ 6, true, nil, nil ] ])
    expect(firm.working_hours).to eq("حسب الموسم")
  end

  it "shows the saved hours back in the form and on the firm page" do
    firm.hours.create!(day_of_week: 2, opens_minute: 600, closes_minute: 1320)

    get "/admin/firms/#{firm.id}/edit"
    expect(response.body).to include(%(name="firm[week][2][opens_at_1]"), %(value="10:00"), %(value="22:00"))

    get "/admin/firms/#{firm.id}"
    expect(response.body).to include("<dt>الاثنين</dt>", "10:00–22:00", "النص القديم: حسب الموسم")
  end

  it "keeps the old hours and shows the error on a half-filled range" do
    firm.hours.create!(day_of_week: 2, opens_minute: 600, closes_minute: 1320)

    patch "/admin/firms/#{firm.id}", params: { firm: { name: "اسم جديد", week: week(0 => { opens_at_1: "09:00" }) } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include(I18n.t("errors.api.invalid_hours"))
    expect(firm.reload.name).not_to eq("اسم جديد")
    expect(firm.hours.pluck(:day_of_week)).to eq([ 2 ])
  end

  it "marks a firm open around the clock with a note" do
    patch "/admin/firms/#{firm.id}", params: { firm: { open_24h: "1", hours_note: "بالحجز المسبق", week: week } }

    expect(firm.reload).to have_attributes(open_24h: true, hours_note: "بالحجز المسبق")
    expect(firm.hours).to be_empty
  end
end
