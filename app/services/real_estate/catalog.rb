module RealEstate
  # The real estate section of the market (عقارات وأراضي): a parent listing category, its five
  # sub-types, and the attributes each one asks for. Option values are English keys (the API
  # contract); the Arabic labels are what the apps print.
  #
  # sync! creates what is missing and updates labels, options and limits in place, matching on the
  # category `key` and the definition `key`, so it is safe to run again (seeds, the data migration,
  # bin/rails marketplace:sync_real_estate). It never deletes a definition: listings may hold its
  # values. The categories' names, icons, order and visibility are the dashboard's once they exist
  # (/admin/listing_categories): sync! sets them only on a category it creates.
  module Catalog
    ROOT_KEY = "real_estate"

    PARENT = { key: ROOT_KEY, name: "عقارات وأراضي", icon: "real_estate" }.freeze

    SUB_TYPES = [
      { key: "flat", name: "شقة", icon: "flat" },
      { key: "house", name: "بيت", icon: "house" },
      { key: "farm_land", name: "أرض زراعية", icon: "farm_land" },
      { key: "building_plot", name: "أرض مباني", icon: "building_plot" },
      { key: "shop", name: "محل / مخزن", icon: "shop" }
    ].freeze

    FURNISHING = [ [ "empty", "فاضية" ], [ "furnished", "مفروشة" ], [ "super_lux", "سوبر لوكس" ], [ "semi_finished", "نص تشطيب" ] ].freeze
    METERS = [ [ "electricity", "كهرباء" ], [ "water", "مياه" ], [ "gas", "غاز" ] ].freeze

    def self.number(key, label, unit: nil, min: 0, max: 1_000_000, integer: true, required: false, deal_type: nil)
      { key:, value_type: "number", label_ar: label, unit:, min_value: min, max_value: max, integer_only: integer, required:, deal_type: }
    end

    def self.choice(key, label, options, multi: false, required: false)
      { key:, value_type: multi ? "multi_enum" : "enum", label_ar: label, required:,
        options: options.map { |value, option_label| { value:, label: option_label } } }
    end

    def self.text(key, label, max: 80) = { key:, value_type: "text", label_ar: label, max_value: max }
    def self.bool(key, label) = { key:, value_type: "bool", label_ar: label }

    AREA_M2 = number("area_m2", "المساحة", unit: "م²", min: 5, max: 100_000, required: true).freeze

    DEFINITIONS = {
      # Inherited by every sub-type. Text only: the apps never upload document images.
      ROOT_KEY => [
        choice("papers_status", "الورق", [ [ "registered", "مسجل" ], [ "preliminary_contract", "عقد ابتدائي" ],
                                         [ "possession", "حيازة" ], [ "power_of_attorney", "توكيل" ] ], required: true)
      ],
      "flat" => [
        AREA_M2,
        number("floor", "الدور", min: 0, max: 50),
        number("rooms", "عدد الأوض", min: 1, max: 20, required: true),
        number("bathrooms", "عدد الحمامات", min: 1, max: 10),
        choice("furnishing", "التشطيب", FURNISHING, required: true),
        choice("meters", "العدادات", METERS, multi: true),
        number("deposit", "التأمين", unit: "ج", min: 0, max: 10_000_000, deal_type: :rent),
        text("available_from", "متاحة من", max: 40)
      ],
      "house" => [
        AREA_M2,
        number("floors_count", "عدد الأدوار", min: 1, max: 20),
        number("rooms", "عدد الأوض", min: 1, max: 40),
        choice("furnishing", "التشطيب", FURNISHING),
        choice("meters", "العدادات", METERS, multi: true)
      ],
      "farm_land" => [
        # Total سهم: 1 فدان = 24 قيراط, 1 قيراط = 24 سهم (RealEstate::Area). Up to 1,000 فدان.
        number("area_sahm", "المساحة", unit: "سهم", min: 1, max: 576_000, required: true),
        choice("irrigation", "الري", [ [ "canal", "ترعة" ], [ "pump", "طلمبة" ], [ "artesian", "ارتوازي" ] ], required: true),
        choice("access", "الوصول", [ [ "road", "على طريق" ], [ "track", "على مدق" ] ]),
        text("current_crop", "الزرعة الحالية", max: 40),
        text("soil", "نوع التربة", max: 40),
        text("available_from", "متاحة من", max: 40)
      ],
      "building_plot" => [
        AREA_M2,
        choice("inside_kordon", "داخل الكردون", [ [ "yes", "أيوه" ], [ "no", "لأ" ], [ "unsure", "مش متأكد" ] ], required: true),
        number("street_width_m", "عرض الشارع", unit: "م", min: 1, max: 100, integer: false),
        choice("utilities", "المرافق", METERS, multi: true)
      ],
      "shop" => [
        AREA_M2,
        number("street_width_m", "عرض الشارع", unit: "م", min: 1, max: 100, integer: false),
        bool("on_main_street", "على الشارع الرئيسي"),
        text("suitable_for", "يصلح لـ", max: 80)
      ]
    }.freeze

    # Which price units each sub-type takes, by deal (Listing#price_unit).
    PRICE_UNITS = {
      "flat" => { "sale" => %w[ total per_m2 ], "rent" => %w[ per_month total ] },
      "house" => { "sale" => %w[ total per_m2 ], "rent" => %w[ per_month total ] },
      "farm_land" => { "sale" => %w[ total per_qirat ], "rent" => %w[ per_feddan_year total ] },
      "building_plot" => { "sale" => %w[ total per_m2 per_qirat ], "rent" => %w[ total ] },
      "shop" => { "sale" => %w[ total per_m2 ], "rent" => %w[ per_month total ] }
    }.freeze

    def self.sync!
      ListingCategory.transaction do
        parent = upsert_category(PARENT, parent: nil, position: next_position)
        SUB_TYPES.each_with_index { |attrs, index| upsert_category(attrs, parent:, position: index) }
        DEFINITIONS.each do |category_key, definitions|
          category = ListingCategory.find_by!(key: category_key)
          definitions.each_with_index do |attrs, index|
            definition = category.attribute_definitions.find_or_initialize_by(key: attrs[:key])
            definition.update!(attrs.except(:key).merge(sort_order: index))
          end
        end
        parent
      end
    end

    # A category made in the dashboard under the same name is adopted (names are unique), so a
    # clash cannot stop the data migration. One that has its key keeps the name and icon the
    # dashboard gave it.
    def self.upsert_category(attrs, parent:, position:)
      if (category = ListingCategory.find_by(key: attrs[:key]))
        category.update!(parent:)
      else
        category = ListingCategory.where(key: nil).find_by("LOWER(name) = LOWER(?)", attrs[:name]) ||
          ListingCategory.new(position:)
        category.update!(key: attrs[:key], name: attrs[:name], icon: attrs[:icon], parent:)
      end
      category
    end

    # A new parent goes after the existing top-level categories; an existing one keeps its place.
    def self.next_position
      existing = ListingCategory.find_by(key: ROOT_KEY)
      existing ? existing.position : (ListingCategory.where(parent_id: nil).maximum(:position) || 0) + 1
    end
    private_class_method :upsert_category, :next_position
  end
end
