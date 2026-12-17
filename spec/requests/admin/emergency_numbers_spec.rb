require "rails_helper"

RSpec.describe "Admin emergency numbers", type: :request do
  let!(:super_admin) { sign_in_admin }

  it "lists numbers with their section, filters and Home label" do
    EmergencyNumber.create!(name: "شرطة النجدة", number: "122", category: "critical", tags: %w[immediate],
                            show_on_home: true, home_label: "النجدة", alternative_number: "0133222979")

    get "/admin/emergency_numbers"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("شرطة النجدة", "الحالات الحرجة والطوارئ", "طوارئ فورية", "النجدة", "0133222979")
  end

  it "creates a number with every directory field from the form" do
    get "/admin/emergency_numbers/new"
    expect(response.body).to include("طوخ والقليوبية", "مستشفى")

    expect {
      post "/admin/emergency_numbers", params: { emergency_number: {
        name: "مستشفى طوخ المركزي", number: "013 2460 004", alternative_number: "", position: 6,
        category: "local_services", icon: "hospital", tags: [ "", "local_services", "health" ],
        show_on_home: "0", home_label: ""
      } }
    }.to change(EmergencyNumber, :count).by(1)

    expect(response).to redirect_to("/admin/emergency_numbers")
    expect(EmergencyNumber.last).to have_attributes(
      number: "0132460004", alternative_number: nil, category: "local_services", icon: "hospital",
      tags: %w[ local_services health ], show_on_home: false, home_label: nil
    )
  end

  it "clears every filter when none is ticked, and refuses an unknown section" do
    number = EmergencyNumber.create!(name: "الإسعاف", number: "123", tags: %w[immediate])

    patch "/admin/emergency_numbers/#{number.id}", params: { emergency_number: { tags: [ "" ], show_on_home: "1" } }
    expect(number.reload).to have_attributes(tags: [], show_on_home: true)

    patch "/admin/emergency_numbers/#{number.id}", params: { emergency_number: { category: "hospitals" } }
    expect(response).to have_http_status(:unprocessable_content)
  end
end
