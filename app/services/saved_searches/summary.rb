module SavedSearches
  # A saved search's filters as one Arabic line for its card: "٢–٣ أوض · لحد ٢٬٥٠٠ ج",
  # "لحد ١٢ قيراط · ري ترعة", "داخل الكردون · لحد ٢٠٠ م²". Empty when it has no filters.
  module Summary
    module_function

    def for(search)
      f = search.filters.to_h
      parts = [ rooms(f["rooms"]), area(f, search.category), options(f, "furnishing"), options(f, "irrigation"),
                kordon(f["inside_kordon"]), price(f), f["advertiser_type"] == "owner" ? "من المالك" : nil,
                f["is_inspected"] == "true" ? "تمت المعاينة" : nil, f["q"].presence && "«#{f['q']}»" ]
      parts.compact.join(" · ")
    end

    def rooms(value)
      return unless value

      numbers = value.split(",").map(&:to_i).sort
      contiguous = numbers.each_cons(2).all? { |a, b| b == a + 1 }
      text = if numbers.size == 1 then RealEstate::Format.integer(numbers.first)
      elsif contiguous then "#{RealEstate::Format.integer(numbers.first)}–#{RealEstate::Format.integer(numbers.last)}"
      else numbers.map { RealEstate::Format.integer(_1) }.join("، ")
      end
      numbers == [ 1 ] ? "أوضة واحدة" : "#{text} أوض"
    end

    def area(f, _category)
      min, max = f["min_area"], f["max_area"]
      return unless min || max

      unit = f["area_unit"] == "qirat" ? "قيراط" : "م²"
      fmt = ->(v) { RealEstate::Format.decimal(v, 2) }
      if min && max then "من #{fmt.(min)} لـ #{fmt.(max)} #{unit}"
      elsif max then "لحد #{fmt.(max)} #{unit}"
      else "#{fmt.(min)} #{unit} أو أكتر"
      end
    end

    def price(f)
      min, max = f["min_price"]&.to_i, f["max_price"]&.to_i
      if min && max then "من #{RealEstate::Pricing.headline(min)} لـ #{RealEstate::Pricing.headline(max)}"
      elsif max then "لحد #{RealEstate::Pricing.headline(max)}"
      elsif min then "من #{RealEstate::Pricing.headline(min)}"
      end
    end

    def options(f, key)
      values = f[key]&.split(",")
      return unless values

      labels = RealEstate::Catalog::FURNISHING.to_h.merge(RealEstate::Facts::IRRIGATION)
      values.map { labels[_1] || _1 }.join(" أو ")
    end

    def kordon(value)
      value && value.split(",").map { RealEstate::Facts::KORDON[_1] }.compact.join(" أو ")
    end
  end
end
