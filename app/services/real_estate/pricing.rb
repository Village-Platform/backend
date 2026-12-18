module RealEstate
  # The whole price of a listing priced per unit, and the line the apps print under it.
  #
  #   total            the price is for everything (or per rent_period when for rent)
  #   per_m2           × area in m²
  #   per_qirat        × area in قيراط (farm land from سهم; a plot from m²)
  #   per_feddan_year  × area in فدان, a year's rent of farm land
  #   per_month        a month's rent
  module Pricing
    PERIODS = { "monthly" => "شهرياً", "yearly" => "سنوياً", "season" => "للموسم" }.freeze
    UNIT_SUFFIX = { "per_m2" => "للمتر", "per_qirat" => "للقيراط", "per_feddan_year" => "للفدان في السنة" }.freeze

    module_function

    # Integer pounds, or nil without a price (free). area_m2 / sahm are the listing's area.
    def total(price:, price_unit:, area_m2: nil, sahm: nil)
      return if price.nil?

      multiplier = case price_unit.to_s
      when "per_m2" then area_m2
      when "per_qirat" then sahm ? Area.sahm_to_qirat(sahm) : (area_m2 && Area.m2_to_qirat(area_m2))
      when "per_feddan_year" then sahm ? Area.sahm_to_feddan(sahm) : (area_m2 && Area.m2_to_qirat(area_m2) / Area::QIRAT_PER_FEDDAN)
      else 1
      end
      return if multiplier.nil?

      (BigDecimal(price.to_s) * BigDecimal(multiplier.to_s)).round
    end

    # "٣٠٠٬٠٠٠ ج للقيراط · إجمالي ٣٫٦ مليون", "٢٬٥٠٠ ج شهرياً", "١٫٢ مليون ج · قابل للتفاوض".
    def text(price:, price_type:, price_unit:, total:, rent_period: nil)
      return "ببلاش" if price_type.to_s == "free" || price.nil?

      unit = price_unit.to_s
      line = case unit
      when "per_month" then "#{Format.integer(price)} ج شهرياً"
      when "per_m2", "per_qirat"
        [ "#{Format.integer(price)} ج #{UNIT_SUFFIX[unit]}", total && "إجمالي #{Format.money(total)}" ].compact.join(" · ")
      when "per_feddan_year"
        [ "#{Format.integer(price)} ج #{UNIT_SUFFIX[unit]}", total && "إجمالي #{Format.money(total)} في السنة" ].compact.join(" · ")
      else
        [ headline(price), PERIODS[rent_period.to_s] ].compact.join(" ")
      end
      price_type.to_s == "negotiable" ? "#{line} · قابل للتفاوض" : line
    end

    def headline(amount) = amount >= 1_000_000 ? "#{Format.money(amount)} ج" : "#{Format.integer(amount)} ج"
  end
end
