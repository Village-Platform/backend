# The marketplace's limits: what a super admin set on the dashboard's "إعدادات السوق" page
# (AppSetting, the market_* keys), else config/marketplace.yml (and its ENV overrides).
#
# Read through here, never from the YAML: the values change without a deploy. They are cached for
# CACHE_TTL in each process, so a change reaches every pod within that time (the process that saved
# it drops its copy at once).
module MarketSettings
  CACHE_KEY = "market_settings/v1".freeze
  CACHE_TTL = 30.seconds

  module_function

  def listing_days = integer("listing_days")
  def max_open_listings = integer("max_open_listings")
  def max_listings_per_day = integer("max_listings_per_day")
  def reports_to_review = integer("reports_to_review")
  def real_estate_listing_days = integer("real_estate_listing_days")
  def real_estate_max_images = integer("real_estate_max_images")
  def wanted_request_days = integer("wanted_request_days")
  def max_open_wanted_requests = integer("max_open_wanted_requests")
  def max_saved_searches = integer("max_saved_searches")
  def saved_search_push_gap_minutes = integer("saved_search_push_gap_minutes")

  # Words that flag a listing for review (Listing#blocked_words).
  def blocked_words
    stored = values["blocked_words"]
    stored ? stored.split("\n") : defaults[:blocked_words].to_a.map(&:to_s)
  end

  def listing_duration = listing_days.days
  def wanted_request_duration = wanted_request_days.days
  def saved_search_push_gap = saved_search_push_gap_minutes.minutes

  # The YAML's value of a setting (shown on the dashboard as the default).
  def default(name)
    value = defaults[name.to_sym]
    value.is_a?(Array) ? value.join("\n") : value
  end

  def reload! = Rails.cache.delete(CACHE_KEY)

  # { "listing_days" => "45", ... }: the values set on the dashboard, without the market_ prefix.
  def values
    Rails.cache.fetch(CACHE_KEY, expires_in: CACHE_TTL) do
      AppSetting.where("key LIKE 'market\\_%'").pluck(:key, :value).to_h { |key, value| [ key.delete_prefix("market_"), value ] }
    end
  end

  def integer(name)
    stored = values[name]
    stored ? stored.to_i : Integer(defaults.fetch(name.to_sym))
  end

  def defaults = Rails.configuration.x.marketplace
  private_class_method :integer, :defaults
end
