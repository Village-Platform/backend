module RealEstate
  # The PWA's names for itself (pwa/src/lib/version.ts): "ios" on an iPhone or iPad, "web" elsewhere.
  # It ships with every deploy, so it always reads price_text.
  WEB_PLATFORMS = %w[web ios].freeze

  # Whether a client can show real estate listings: the PWA, and the Android app from
  # `real_estate_min_app_version` (config/marketplace.yml) on. Older Android apps read `price`
  # alone, which is the price per unit (m², قيراط, month) here, so the market, the categories and
  # the home feed leave real estate out for them until they update. A compatibility check, not
  # access control: the version and platform come from client headers.
  def self.supported?(context)
    return true if WEB_PLATFORMS.include?(context.platform)

    minimum = FeatureFlags::Context.parse_version(Rails.configuration.x.marketplace.real_estate_min_app_version)
    return true unless minimum

    context.platform == "android" && context.app_version.present? && context.app_version >= minimum
  end
end
