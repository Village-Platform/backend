require "rails_helper"

RSpec.describe "db/seeds.rb" do
  around do |example|
    previous = ENV["SEED_DEMO"]
    ENV["SEED_DEMO"] = "1"
    example.run
  ensure
    ENV["SEED_DEMO"] = previous
  end

  def seed!
    expect { Rails.application.load_seed }.to output.to_stdout
  end

  it "imports the demo firms as visible listings" do
    seed!

    expect(Firm.visible.count).to eq(79)
    Category.where.not(name: [ "مواصلات", "مدرسون" ]).find_each do |category|
      expect(Firm.visible.where(category:)).to exist, "no visible firm in #{category.name}"
    end
    expect(Firm.pending).to be_empty
    expect(Firm.suspended).to be_empty
  end

  it "keeps the welcome announcement" do
    seed!

    expect(Article.count).to eq(1)
    expect(Article.published).to contain_exactly(Article.find_by!(title: "مرحباً بكم في تطبيق أجهور الكبرى"))
    expect(Article.first).to be_announcement
  end

  it "imports the real places from Google Maps" do
    seed!

    real = Firm.where("description LIKE ?", "%خرائط جوجل%")
    expect(real.count).to eq(79)
    expect(real.active.count).to eq(79)
    expect(real.pending).to be_empty
    expect(real.suspended).to be_empty
    expect(real.distinct.pluck(:owner_id)).to eq([ User.super_admin.first.id ])

    pharmacy = Firm.find_by!(name: "صيدليات العمري [ اجهور الكبري ]")
    expect(pharmacy.category.name).to eq("صيدليات")
    expect(pharmacy.phone).to eq("01008501029") # "+201008501029" in the source, normalized
    expect(pharmacy.address).to eq("أول شارع الشكارة, Aghour Al Kubra, Toukh, Al-Qalyubia Governorate 13731, Egypt")
    expect(pharmacy.latitude).to eq(BigDecimal("30.298964"))
  end

  it "is idempotent" do
    seed!
    counts = [ User.count, Firm.count, Article.count, Category.count, ListingCategory.count, ActiveStorage::Attachment.count, FeatureFlag.count ]

    seed!

    expect([ User.count, Firm.count, Article.count, Category.count, ListingCategory.count, ActiveStorage::Attachment.count, FeatureFlag.count ]).to eq(counts)
  end

  it "keeps a flag switched on from the dashboard on" do
    seed!
    flag = FeatureFlag.create!(key: "beta_feature", enabled: true)
    seed!

    expect(flag.reload.enabled).to be(true)
  end

  it "attaches the default icon image to every seeded category" do
    seed!

    expect(Category.count).to eq(12)
    Category.find_each do |category|
      expect(category.icon_image).to be_attached, "#{category.name} has no icon image"
      expect(category.icon_image.filename.to_s).to eq("#{category.icon}.png")
    end
  end

  it "seeds the eight marketplace categories in order, then real estate with its five sub-types" do
    seed!

    expect(ListingCategory.roots.active.ordered.pluck(:name)).to eq(
      %w[ موبايلات\ وأجهزة أجهزة\ منزلية أثاث عربيات\ وموتوسيكلات مواشي\ وطيور مستلزمات\ زراعية ملابس أخرى عقارات\ وأراضي ]
    )
    real_estate = ListingCategory.find_by!(key: "real_estate")
    expect(real_estate.children.pluck(:key)).to eq(%w[ flat house farm_land building_plot shop ])
    expect(ListingAttributeDefinition.where(category: real_estate.children).count).to be > 20
    expect(ListingCategory.pluck(:icon)).to all(match(/\A[a-z_]+\z/))
  end

  it "seeds the everyone topic and a public news topic, once" do
    seed!
    seed!

    expect(Topic.pluck(:key)).to contain_exactly("all", "news")
    expect(Topic.find_by!(key: "all")).to have_attributes(system: true, public: false)
    expect(Topic.find_by!(key: "news")).to have_attributes(system: false, public: true)
  end
end
