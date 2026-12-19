module RealEstate
  # What a list card shows about a property in a few Arabic chips, by sub-type: "٣ أوض",
  # "١٢٠ م²", "الدور التاني", "مفروشة". At most five; a value the listing leaves out is skipped.
  module Facts
    MAX = 5
    ORDINALS = %w[ الأرضي الأول التاني التالت الرابع الخامس السادس السابع التامن التاسع العاشر ].freeze
    IRRIGATION = { "canal" => "ري ترعة", "pump" => "ري طلمبة", "artesian" => "ري ارتوازي" }.freeze
    KORDON = { "yes" => "داخل الكردون", "no" => "خارج الكردون", "unsure" => "الكردون مش مؤكد" }.freeze

    module_function

    # specs: the attribute values; sub_type: the category key; definitions: for option labels.
    def for(sub_type:, specs:, definitions:)
      label = ->(key) { option_label(definitions, key, specs[key]) }
      chips = case sub_type.to_s
      when "flat"
        [ rooms(specs["rooms"]), area_m2(specs["area_m2"]), floor(specs["floor"]), label.("furnishing"), bathrooms(specs["bathrooms"]) ]
      when "house"
        [ area_m2(specs["area_m2"]), floors(specs["floors_count"]), rooms(specs["rooms"]), label.("furnishing") ]
      when "farm_land"
        [ specs["area_sahm"] && Area.land_display(sahm: specs["area_sahm"]).first, IRRIGATION[specs["irrigation"]],
          label.("access"), specs["current_crop"].presence && "مزروعة #{specs['current_crop']}" ]
      when "building_plot"
        [ area_m2(specs["area_m2"]), KORDON[specs["inside_kordon"]], street(specs["street_width_m"]), joined(definitions, "utilities", specs["utilities"]) ]
      when "shop"
        [ area_m2(specs["area_m2"]), (specs["on_main_street"] ? "على الشارع الرئيسي" : nil), street(specs["street_width_m"]),
          specs["suitable_for"].presence && "يصلح #{specs['suitable_for']}" ]
      else
        []
      end
      chips << "ورق مسجل" if specs["papers_status"] == "registered"
      chips.compact.first(MAX)
    end

    def rooms(count)
      return if count.nil?

      case count.to_i
      when 1 then "أوضة واحدة"
      when 2 then "أوضتين"
      when 3..10 then "#{Format.integer(count)} أوض"
      else "#{Format.integer(count)} أوضة"
      end
    end

    def bathrooms(count)
      return if count.nil?

      count.to_i == 1 ? "حمام واحد" : (count.to_i == 2 ? "حمامين" : "#{Format.integer(count)} حمامات")
    end

    def floors(count)
      return if count.nil?

      case count.to_i
      when 1 then "دور واحد"
      when 2 then "دورين"
      when 3..10 then "#{Format.integer(count)} أدوار"
      else "#{Format.integer(count)} دور"
      end
    end

    def floor(number)
      return if number.nil?

      ORDINALS[number.to_i] ? "الدور #{ORDINALS[number.to_i]}" : "الدور #{Format.integer(number)}"
    end

    def area_m2(m2) = m2 && "#{Format.decimal(m2, 2)} م²"
    def street(width) = width && "شارع #{Format.decimal(width, 1)} م"

    def option_label(definitions, key, value)
      return if value.nil?

      definitions.find { _1.key == key }&.option_label(value)
    end

    def joined(definitions, key, values)
      labels = Array(values).filter_map { option_label(definitions, key, _1) }
      labels.empty? ? nil : labels.to_sentence(words_connector: " و", two_words_connector: " و", last_word_connector: " و")
    end
  end
end
