module Dorfsys
  # A restaurant's menu from DorfSys, cached for TTL like DorfSys's own Cache-Control. Errors are not
  # cached: the caller answers 404 (Dorfsys::NotFound) or 503, and the next request tries again.
  module Menus
    TTL = 60.seconds

    # A Dorfsys::Menu with an etag: DorfSys's, or a digest of the menu when it sent none.
    def self.fetch(slug)
      cached = Rails.cache.fetch("dorfsys:menu:#{slug}", expires_in: TTL) do
        menu = Dorfsys.client.menu(slug)
        { "data" => menu.data, "etag" => menu.etag.presence || %("#{Digest::SHA256.hexdigest(menu.data.to_json).first(16)}") }
      end
      Menu.new(data: cached["data"], etag: cached["etag"])
    end
  end
end
