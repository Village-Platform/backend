require "rails_helper"

RSpec.describe "Admin show-page tabs", type: :request do
  before { sign_in_admin }

  def page = Nokogiri::HTML(response.body)
  def panel(key) = page.at_css("[data-tab-panel=#{key}]")

  it "opens on the details tab and lists every association with its count" do
    user = create(:user)
    create_list(:firm, 2, owner: user)

    get "/admin/users/#{user.id}"

    tabs = page.css("[role=tab]").map { |tab| tab["data-tab"] }
    expect(tabs).to eq(%w[ details firms articles listings devices notifications topics favorites reactions comments reports ])
    expect(page.at_css("#tab-firms .rtab-count").text).to eq("2")
    expect(panel(:details)["hidden"]).to be_nil
    expect(panel(:firms)["hidden"]).not_to be_nil
  end

  it "opens the tab named in ?tab= and ignores an unknown one" do
    user = create(:user)

    get "/admin/users/#{user.id}", params: { tab: "devices" }
    expect(panel(:devices)["hidden"]).to be_nil
    expect(panel(:details)["hidden"]).not_to be_nil

    get "/admin/users/#{user.id}", params: { tab: "nope" }
    expect(panel(:details)["hidden"]).to be_nil
  end

  it "pages one tab without moving the others, and keeps the page on that tab" do
    category = create(:category)
    create_list(:firm, Pagination::DEFAULT_PER_PAGE + 1, category:)

    get "/admin/categories/#{category.id}", params: { tab: "firms", firms_page: 2 }

    expect(panel(:firms).css("tbody tr").size).to eq(1)
    expect(panel(:firms).css(".pagination a[href*='firms_page']").map { _1["href"] }).to all(include("tab=firms"))
  end

  it "gives every show page with associations a tab row" do
    firm = create(:firm)
    article = create(:article)

    get "/admin/firms/#{firm.id}"
    expect(page.css("[role=tab]").map { _1["data-tab"] }).to eq(%w[ details category owner reviewer images hours advertisements favorites ])

    get "/admin/articles/#{article.id}"
    expect(page.css("[role=tab]").map { _1["data-tab"] }).to eq(%w[ details author reviewer notify_topic content images comments reactions favorites campaign ])
  end

  it "shows a belongs_to record as a summary card, or says there is none" do
    firm = create(:firm)

    get "/admin/firms/#{firm.id}", params: { tab: "owner" }
    expect(panel(:owner).text).to include(firm.owner.name, firm.owner.phone)
    expect(panel(:owner).at_css("a[href='/admin/users/#{firm.owner.id}']")).to be_present
    expect(panel(:reviewer).text).to include("لم يراجعه أحد بعد")
  end
end
