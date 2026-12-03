require "rails_helper"

# The firm page shows every column a reviewer needs to judge a submission.
RSpec.describe "Admin firm details", type: :request do
  let(:firm) do
    travel_to(Time.zone.local(2026, 3, 1, 10)) do
      create(:firm, :pending, whatsapp: "01099999999", address: "شارع السد", working_hours: "يوميًا ٩ص - ١١م",
                              latitude: 30.298964, longitude: 31.143155, description: "سباكة وصرف صحي")
    end
  end

  before do
    firm
    travel_to(Time.zone.local(2026, 3, 2, 12)) { firm.update!(description: "سباكة وصرف صحي وتسليك") }
  end

  it "shows every field to a super admin, with links to the category and the owner" do
    sign_in_admin
    get "/admin/firms/#{firm.id}"

    expect(response).to have_http_status(:ok)
    body = response.body
    expect(body).to include("##{firm.id}")
    expect(body).to include(%(href="/admin/categories/#{firm.category_id}/edit"))
    expect(body).to include(%(href="/admin/users/#{firm.owner_id}"))
    expect(body).to include("صاحب منشأة") # the owner's role (enums.user.role.firm_admin)
    expect(body).to include(firm.phone, "01099999999", "شارع السد", "يوميًا ٩ص - ١١م")
    expect(body).to include("30.298964, 31.143155")
    expect(body).to include("سباكة وصرف صحي وتسليك")
    expect(body).to include("2026-03-01 10:00", "2026-03-02 12:00") # created, last edited
  end

  it "shows the category to a reviewer without linking to pages they cannot open" do
    sign_in_admin(create(:user, :admin, password: "password123"))
    get "/admin/firms/#{firm.id}"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(firm.category.name)
    expect(response.body).not_to include(%(href="/admin/categories/#{firm.category_id}/edit"))
  end
end
