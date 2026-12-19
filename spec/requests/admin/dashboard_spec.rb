require "rails_helper"

RSpec.describe "Admin dashboard", type: :request do
  before { sign_in_admin }

  it "renders the stat tiles" do
    get "/admin"
    [ "إجمالي الأهالي", "الأنشطة المسجلة", "المقالات المنشورة" ].each do |label|
      expect(response.body).to include(label)
    end
  end

  it "renders the action card" do
    get "/admin"
    expect(response.body).to include("تحتاج إجراءك")
  end

  it "counts visible firms per category" do
    firm = create(:firm)
    create(:firm, category: firm.category, owner: firm.owner)

    get "/admin"
    bars = Nokogiri::HTML(response.body).at_css(".bars")
    expect(bars).to be_present
    row = bars.css(".bar-row").find { |r| r.at_css(".bar-head span").text == firm.category.name }
    expect(row).to be_present
    expect(row.at_css(".bar-head b").text).to eq("2")
  end

  it "renders without raising when there are no firms at all" do
    get "/admin"
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("لا توجد أنشطة بعد")
  end

  it "shows nothing about subscriptions or revenue" do
    get "/admin"
    expect(response.body).not_to include("اشتراك")
    expect(response.body).not_to include("الإيرادات")
    expect(Nokogiri::HTML(response.body).css(".chart")).to be_empty
  end

  it "queues pending firms, articles, listings and wanted requests" do
    create(:firm, status: :pending)
    create(:listing)
    create(:listing, :flat)
    get "/admin"
    rows = Nokogiri::HTML(response.body).css(".todo-row")
    expect(rows.map { |row| row["href"] }).to contain_exactly(admin_firms_path(status: "pending"),
                                                              admin_articles_path(review_status: "pending"),
                                                              admin_listings_path(status: "pending"),
                                                              admin_wanted_requests_path(status: "pending"))
    expect(rows.first.at_css(".count").text).to eq("1")
    expect(rows.find { _1["href"] == admin_listings_path(status: "pending") }.at_css(".count").text).to eq("2")
  end

  it "lists recent activity newest first" do
    create(:firm, name: "صيدلية الشفاء")
    get "/admin"
    feed = Nokogiri::HTML(response.body).at_css(".feed")
    expect(feed.text).to include("صيدلية الشفاء")
  end

  it "links the quick actions" do
    get "/admin"
    [ new_admin_firm_path, new_admin_article_path, new_admin_category_path ].each do |path|
      expect(response.body).to include(path)
    end
  end
end
