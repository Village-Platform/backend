module Listings
  # The market's filters, from GET /api/v1/listings and saved searches alike, so a saved search
  # finds exactly what the same filters show in the app.
  #
  #   category_id     a category; a parent (عقارات وأراضي) covers its sub-types
  #   sub_type        real estate sub-type keys, comma-separated (flat,house)
  #   q               every word in the title or description (Arabic-folded)
  #   condition, price_type, deal_type, advertiser_type
  #   min_price, max_price   on the whole price (total_price); a free item counts as 0
  #   min_area, max_area     with area_unit m2 (default) or qirat
  #   rooms           exact numbers, comma-separated ("2,3")
  #   furnishing, inside_kordon, irrigation   option values, comma-separated
  #   is_inspected    true: only listings an admin has inspected
  #
  # normalize turns raw params into the stored form (strings, only known keys) and raises
  # ActionController::ParameterMissing (400) on a value it does not know; apply narrows a scope.
  module Filter
    KEYS = %w[ category_id sub_type q condition price_type deal_type advertiser_type min_price max_price
               min_area max_area area_unit rooms furnishing inside_kordon irrigation is_inspected ].freeze
    AREA_UNITS = %w[ m2 qirat ].freeze
    SPEC_OPTIONS = {
      "furnishing" => RealEstate::Catalog::FURNISHING.map(&:first),
      "inside_kordon" => %w[ yes no unsure ],
      "irrigation" => %w[ canal pump artesian ]
    }.freeze
    SUB_TYPES = RealEstate::Catalog::SUB_TYPES.map { _1[:key] }.freeze
    MAX_AREA_M2 = 1_000_000_000

    module_function

    def normalize(params)
      raw = params.respond_to?(:to_unsafe_h) ? params.to_unsafe_h : params.to_h
      raw = raw.stringify_keys.slice(*KEYS).transform_values { _1.to_s.strip }.compact_blank
      raw.each do |key, value|
        case key
        when "category_id" then integer(key, value, max: 2**31)
        when "sub_type" then list(key, value) { SUB_TYPES.include?(_1) }
        when "condition" then enum(key, value, Listing.conditions)
        when "price_type" then enum(key, value, Listing.price_types)
        when "deal_type" then enum(key, value, Listing.deal_types)
        when "advertiser_type" then enum(key, value, Listing.advertiser_types)
        when "min_price", "max_price" then integer(key, value, max: 10**15)
        when "min_area", "max_area" then number(key, value)
        when "area_unit" then raise ActionController::ParameterMissing, key unless AREA_UNITS.include?(value)
        when "rooms" then list(key, value) { _1.match?(/\A\d{1,2}\z/) }
        when "furnishing", "inside_kordon", "irrigation" then list(key, value) { SPEC_OPTIONS[key].include?(_1) }
        when "is_inspected" then raise ActionController::ParameterMissing, key unless %w[ true false ].include?(value)
        end
      end
      raw
    end

    def apply(scope, filters)
      f = filters.stringify_keys
      scope = scope.where(category_id: category_ids(f["category_id"])) if f["category_id"]
      scope = scope.joins(:category).where(category: { key: split(f["sub_type"]) }) if f["sub_type"]
      scope = scope.where(condition: f["condition"]) if f["condition"]
      scope = scope.where(price_type: f["price_type"]) if f["price_type"]
      scope = scope.where(deal_type: f["deal_type"]) if f["deal_type"]
      scope = scope.where(advertiser_type: f["advertiser_type"]) if f["advertiser_type"]
      scope = scope.where(is_inspected: true) if f["is_inspected"] == "true"
      scope = price(scope, f["min_price"], f["max_price"])
      scope = area(scope, f["min_area"], f["max_area"], f["area_unit"])
      scope = scope.where("(listings.specs->>'rooms')::int IN (?)", split(f["rooms"]).map(&:to_i)) if f["rooms"]
      SPEC_OPTIONS.each_key do |key|
        scope = scope.where("listings.specs->>? IN (?)", key, split(f[key])) if f[key]
      end
      scope = scope.search(f["q"]) if f["q"]
      scope
    end

    def category_ids(id)
      category = ListingCategory.find_by(id:)
      category ? category.self_and_children_ids : [ id.to_i ]
    end

    def price(scope, min, max)
      return scope unless min || max

      scope.where("#{Listing::WHOLE_PRICE_SQL} BETWEEN ? AND ?", (min || 0).to_i, (max || Listing::MAX_PRICE * 1000).to_i)
    end

    # In m², or قيراط converted (1 قيراط ≈ 175.03 m²). Listings without an area are left out.
    def area(scope, min, max, unit)
      return scope unless min || max

      to_m2 = ->(value) { unit == "qirat" ? RealEstate::Area.qirat_to_m2(value) : BigDecimal(value) }
      scope.where(area_m2: (min ? to_m2.(min) : 0)..(max ? to_m2.(max) : MAX_AREA_M2))
    end

    def split(value) = value.to_s.split(",").map(&:strip).compact_blank

    def enum(key, value, mapping)
      raise ActionController::ParameterMissing, key unless mapping.key?(value)
    end

    def integer(key, value, max:)
      number = Integer(value, 10)
      raise ActionController::ParameterMissing, key unless number.between?(0, max)
    rescue ArgumentError
      raise ActionController::ParameterMissing, key
    end

    def number(key, value)
      raise ActionController::ParameterMissing, key unless value.match?(/\A\d+(\.\d+)?\z/)
    end

    def list(key, value)
      values = split(value)
      raise ActionController::ParameterMissing, key if values.empty? || !values.all? { yield _1 }
    end
  end
end
