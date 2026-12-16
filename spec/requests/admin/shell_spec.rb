require "rails_helper"

RSpec.describe "Admin shell", type: :request do
  before { sign_in_admin }

  it "renders the grouped sidebar with the design's vocabulary" do
    get "/admin"
    [ "عام", "المحتوى", "الأشخاص", "الإعدادات", "المراجعة", "طلبات المراجعة", "التصنيفات", "الأنشطة", "إعدادات التطبيق" ].each do |label|
      expect(response.body).to include(label)
    end
  end

  it "renders the topbar chrome" do
    get "/admin"
    # Assert the control, not its wording: the placeholder has already changed once, when
    # the firms-scoped box became a global search.
    search = Nokogiri::HTML(response.body).at_css(".topbar [data-admin-search]")
    expect(search).to be_present
    expect(search["placeholder"]).to be_present
    expect(response.body).to include(admin_logout_path)
  end

  it "names the icon-only logout button and confirms before logging out" do
    get "/admin"
    form = Nokogiri::HTML(response.body).at_css(%(form[action="#{admin_logout_path}"]))
    expect(form["data-confirm"]).to be_present
    # Logging out is not destructive, so the dialog must not paint it red like a delete.
    expect(form["data-confirm-tone"]).to eq("neutral")
    expect(form.at_css("button")["aria-label"]).to eq("تسجيل الخروج")
  end

  it "ships the in-page confirm dialog instead of the browser's confirm box" do
    get "/admin"
    page = Nokogiri::HTML(response.body)
    dialog = page.at_css("dialog[data-confirm-dialog]")
    expect(dialog).to be_present
    expect(dialog.css("form[method=dialog] button").map { it["value"] }).to contain_exactly("cancel", "confirm")
    expect(response.body).not_to include("window.confirm")
  end

  it "says whether the mobile drawer is open" do
    get "/admin"
    toggle = Nokogiri::HTML(response.body).at_css("[data-nav-toggle]")
    expect(toggle["aria-controls"]).to eq("sidebar")
    expect(toggle["aria-expanded"]).to eq("false")
  end

  it "renders both brand marks in the sidebar so one shows per theme" do
    get "/admin"
    mark = Nokogiri::HTML(response.body).at_css(".sidebar .brand-mark")
    expect(mark).to be_present
    expect(mark.css("img").map { |img| img["src"] })
      .to contain_exactly("/brand/web/mark.png", "/brand/web/mark-light.png")
  end

  it "renders a theme toggle" do
    get "/admin"
    expect(response.body).to include(admin_theme_path)
  end

  it "shows a theme-aware mark in empty states" do
    get "/admin/users", params: { q: "nothing-matches-this" }
    mark = Nokogiri::HTML(response.body).at_css(".empty .brand-mark")
    expect(mark).to be_present
    expect(mark.css("img").map { |img| img["src"] })
      .to contain_exactly("/brand/web/mark.png", "/brand/web/mark-light.png")
  end
end
