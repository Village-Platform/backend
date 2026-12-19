require "rails_helper"

RSpec.describe "Real estate units and prices" do
  describe RealEstate::Area do
    it "converts فدان, قيراط, سهم and m² (1 فدان = 24 قيراط, 1 قيراط = 24 سهم ≈ 175.03 m²)" do
      expect(described_class.sahm_to_qirat(288)).to eq(12)
      expect(described_class.sahm_to_feddan(288)).to eq(BigDecimal("0.5"))
      expect(described_class.sahm_to_feddan(576)).to eq(1)
      expect(described_class.sahm_to_m2(24)).to eq(BigDecimal("175.03"))
      expect(described_class.sahm_to_m2(576)).to eq(BigDecimal("4200.72"))
      expect(described_class.qirat_to_m2(12)).to eq(BigDecimal("2100.36"))
      expect(described_class.m2_to_qirat(BigDecimal("175.03"))).to eq(1)
      expect(described_class.m2_to_sahm(150)).to eq(21) # 150 / 7.29 = 20.57
    end

    it "shows farm land in every unit, rounding the derived m² to the nearest 10 from 1,000 up" do
      expect(described_class.land_display(sahm: 288)).to eq([ "١٢ قيراط", "٠٫٥ فدان", "٢٨٨ سهم", "≈ ٢٬١٠٠ م²" ])
      expect(described_class.land_display(sahm: 300)).to eq([ "١٢٫٥ قيراط", "٠٫٥٢ فدان", "٣٠٠ سهم", "≈ ٢٬١٩٠ م²" ])
      # Under 0.1 فدان the فدان figure is left out; under 1,000 m² the m² is to the metre.
      expect(described_class.land_display(sahm: 30)).to eq([ "١٫٢٥ قيراط", "٣٠ سهم", "≈ ٢١٩ م²" ])
    end

    it "shows a plot from its m², the other units approximate" do
      expect(described_class.land_display(m2: 150)).to eq([ "١٥٠ م²", "≈ ٠٫٨٦ قيراط", "≈ ٢١ سهم" ])
    end
  end

  describe RealEstate::Pricing do
    it "works out the whole price from the unit price and the area" do
      expect(described_class.total(price: 300_000, price_unit: "per_qirat", sahm: 288)).to eq(3_600_000)
      expect(described_class.total(price: 5_000, price_unit: "per_m2", area_m2: 120)).to eq(600_000)
      expect(described_class.total(price: 20_000, price_unit: "per_feddan_year", sahm: 288)).to eq(10_000)
      # A plot priced per قيراط from its m²: 175.03 m² is exactly one قيراط.
      expect(described_class.total(price: 400_000, price_unit: "per_qirat", area_m2: BigDecimal("350.06"))).to eq(800_000)
      expect(described_class.total(price: 2_500, price_unit: "per_month")).to eq(2_500)
      expect(described_class.total(price: 1_200_000, price_unit: "total")).to eq(1_200_000)
      expect(described_class.total(price: nil, price_unit: "total")).to be_nil
    end

    it "rounds the whole price to the pound" do
      # 100 سهم = 4.1666… قيراط × 10,000 = 41,666.67
      expect(described_class.total(price: 10_000, price_unit: "per_qirat", sahm: 100)).to eq(41_667)
    end

    it "prints the price line in Arabic" do
      expect(described_class.text(price: 300_000, price_type: "fixed", price_unit: "per_qirat", total: 3_600_000))
        .to eq("٣٠٠٬٠٠٠ ج للقيراط · إجمالي ٣٫٦ مليون")
      expect(described_class.text(price: 2_500, price_type: "fixed", price_unit: "per_month", total: 2_500))
        .to eq("٢٬٥٠٠ ج شهرياً")
      expect(described_class.text(price: 30_000, price_type: "negotiable", price_unit: "total", total: 30_000, rent_period: "yearly"))
        .to eq("٣٠٬٠٠٠ ج سنوياً · قابل للتفاوض")
      expect(described_class.text(price: 1_250_000, price_type: "fixed", price_unit: "total", total: 1_250_000))
        .to eq("١٫٢٥ مليون ج")
      expect(described_class.text(price: 5_000, price_type: "fixed", price_unit: "per_m2", total: 600_000))
        .to eq("٥٬٠٠٠ ج للمتر · إجمالي ٦٠٠٬٠٠٠ ج")
      expect(described_class.text(price: 20_000, price_type: "fixed", price_unit: "per_feddan_year", total: 10_000))
        .to eq("٢٠٬٠٠٠ ج للفدان في السنة · إجمالي ١٠٬٠٠٠ ج في السنة")
    end
  end

  describe RealEstate::Facts do
    let(:definitions) { real_estate_category("flat").attribute_definitions_with_parent }

    it "gives a flat's chips in Arabic, at most five" do
      specs = { "rooms" => 3, "area_m2" => 120, "floor" => 2, "furnishing" => "furnished", "bathrooms" => 2, "papers_status" => "registered" }

      expect(described_class.for(sub_type: "flat", specs:, definitions:))
        .to eq([ "٣ أوض", "١٢٠ م²", "الدور التاني", "مفروشة", "حمامين" ])
    end

    it "gives farm land and plot chips" do
      farm = real_estate_category("farm_land").attribute_definitions_with_parent
      expect(described_class.for(sub_type: "farm_land", definitions: farm,
                                 specs: { "area_sahm" => 288, "irrigation" => "canal", "access" => "road", "current_crop" => "قمح" }))
        .to eq([ "١٢ قيراط", "ري ترعة", "على طريق", "مزروعة قمح" ])

      plot = real_estate_category("building_plot").attribute_definitions_with_parent
      expect(described_class.for(sub_type: "building_plot", definitions: plot,
                                 specs: { "area_m2" => 150, "inside_kordon" => "yes", "street_width_m" => 8, "utilities" => %w[ electricity water ] }))
        .to eq([ "١٥٠ م²", "داخل الكردون", "شارع ٨ م", "كهرباء ومياه" ])
    end
  end
end
