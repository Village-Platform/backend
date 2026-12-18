module RealEstate
  # A listing's attribute values (Listing#specs) checked against its category's definitions.
  #
  # The request's values are merged over the stored ones: a blank value removes one, a key the
  # category does not define is an error, and each value is cast by its definition
  # (ListingAttributeDefinition#cast). Stored values the category no longer defines (it changed),
  # or that its deal no longer takes (a deposit on a listing now for sale), are dropped quietly;
  # sent ones are errors. Then every required field must be there.
  module Specs
    Result = Data.define(:specs, :errors)

    module_function

    def validate(definitions:, stored:, input:, deal_type:)
      by_key = definitions.index_by(&:key)
      specs = stored.to_h.slice(*by_key.keys)
      errors = {}

      input.each do |key, raw|
        definition = by_key[key.to_s]
        unless definition
          # A form that changed sub-type may still send the old fields, empty.
          errors[key.to_s] = I18n.t("listing_attributes.errors.unknown") unless blank?(raw)
          next
        end

        if definition.blank_value?(raw)
          specs.delete(definition.key)
        elsif !applies?(definition, deal_type)
          errors[definition.key] = I18n.t("listing_attributes.errors.deal_only_#{definition.deal_type}", label: definition.label_ar)
        else
          value, error = definition.cast(raw)
          error ? errors[definition.key] = error : specs[definition.key] = value
        end
      end

      definitions.each do |definition|
        next specs.delete(definition.key) unless applies?(definition, deal_type)
        next unless definition.required && specs[definition.key].nil? && !errors.key?(definition.key)

        errors[definition.key] = definition.error(:required)
      end

      Result.new(specs:, errors:)
    end

    def blank?(raw) = raw.nil? || (raw.is_a?(Array) ? raw.compact_blank.empty? : raw.to_s.strip.empty?)

    # A rent-only field (the deposit) does not apply to a sale; with no deal yet, everything applies.
    def applies?(definition, deal_type)
      definition.deal_type.nil? || deal_type.nil? || definition.deal_type == deal_type.to_s
    end

    # One value as the details page prints it: "١٢٠ م²", "مفروشة", "كهرباء، مياه", "أيوه".
    def text(definition, value)
      return Area.land_display(sahm: value).join(" · ") if definition.key == "area_sahm"

      case definition.value_type
      when "number" then [ Format.decimal(value, 2), definition.unit ].compact.join(" ")
      when "enum" then definition.option_label(value) || value.to_s
      when "multi_enum" then Array(value).map { definition.option_label(_1) || _1 }.join("، ")
      when "bool" then value ? "أيوه" : "لأ"
      else value.to_s
      end
    end
  end
end
