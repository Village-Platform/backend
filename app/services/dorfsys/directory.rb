module Dorfsys
  # DorfSys's restaurants for the dashboard, read live rather than from Availability's cache, so a
  # super admin links a firm against what DorfSys lists now. `error` is :not_configured or
  # :unreachable (and `restaurants` empty) when the list can't be read; the views word it.
  Directory = Data.define(:restaurants, :error) do
    def self.load
      return new(restaurants: [], error: :not_configured) unless Dorfsys.client.enabled?

      new(restaurants: Dorfsys.client.restaurants, error: nil)
    rescue Dorfsys::Error => e
      Rails.logger.warn("[Dorfsys] dashboard could not read the restaurant list: #{e.class}: #{e.message}")
      new(restaurants: [], error: :unreachable)
    end

    def find(slug) = restaurants.find { _1["slug"] == slug }

    def slugs = restaurants.map { _1["slug"] }

    # "أبو علي (abu-ali)": the Arabic name when there is one.
    def self.label(restaurant)
      "#{restaurant["name_ar"].presence || restaurant["name"]} (#{restaurant["slug"]})"
    end
  end
end
