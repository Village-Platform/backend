class ListingCategorySerializer
  # `sub_types` is empty for a category without them; a listing goes in a sub-type, never its parent.
  def self.render(category)
    {
      id: category.id,
      name: category.name,
      icon: category.icon,
      position: category.position,
      key: category.key,
      parent_id: category.parent_id,
      max_images: category.max_images,
      sub_types: category.children.select(&:active?).map { |child| render(child) }
    }
  end

  # The listing form of a category (GET /listing_categories/:id/attributes): its fields, and for
  # real estate the deals, periods, advertisers and price units it takes, with Arabic labels.
  def self.form(category)
    real_estate = category.real_estate?
    {
      category: render(category),
      attributes: category.attribute_definitions_with_parent.map(&:as_json),
      real_estate:,
      deal_types: real_estate ? labels(Listing.deal_types.keys, :deal_type) : [],
      rent_periods: real_estate ? labels(Listing.rent_periods.keys, :rent_period) : [],
      advertiser_types: real_estate ? labels(Listing.advertiser_types.keys, :advertiser_type) : [],
      price_units: category.price_units.transform_values { |units| labels(units, :price_unit) },
      listing_days: category.listing_duration.in_days.to_i
    }
  end

  def self.labels(values, enum)
    values.map { { value: _1, label: I18n.t("enums.listing.#{enum}.#{_1}") } }
  end
end
