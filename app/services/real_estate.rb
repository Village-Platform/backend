module RealEstate
  # Whether a client can show real estate listings: an Android app from
  # `real_estate_min_app_version` (config/marketplace.yml) on. Older apps and the PWA read `price`
  # alone, which is the price per unit (m², قيراط, month) here, so the market, the categories and
  # the home feed leave real estate out for them. A compatibility check, not access control: the
  # version and platform come from client headers.
  def self.supported?(context)
    minimum = FeatureFlags::Context.parse_version(Rails.configuration.x.marketplace.real_estate_min_app_version)
    return true unless minimum

    context.platform == "android" && context.app_version.present? && context.app_version >= minimum
  end
end
