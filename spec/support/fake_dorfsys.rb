# Stands in for Dorfsys::Client in every example, following docs/partner-api.md: a set of restaurants
# opted in to Aghour, each with a menu, and the requests the app made.
#
#   Dorfsys.client.add_restaurant(slug: "abu-ali", accepting_orders: false)
#   Dorfsys.client.go_down!                         # every call raises Dorfsys::Unavailable
#   Dorfsys.client.fail_next_with(Dorfsys::AuthError.new("revoked"))
#   Dorfsys.client.fail_next_with(Dorfsys::Unavailable.new("slow"), on: :menu)   # only the next menu call
#   Dorfsys.client.requests                         # => [ [ :restaurants ], [ :menu, "abu-ali" ] ]
class FakeDorfsys
  attr_reader :requests

  # A menu in the contract's shape: a plain item, one with sizes and extras (its large size and one
  # extra unavailable), and an unavailable item.
  def self.sample_menu(slug)
    {
      "restaurant_slug" => slug,
      "categories" => [
        {
          "id" => 3,
          "name" => "ساندوتشات",
          "items" => [
            { "id" => 40, "name" => "فول", "description" => "", "price_cents" => 1500, "photo_url" => nil,
              "is_available" => true, "variants" => [], "option_groups" => [] },
            { "id" => 42, "name" => "طعمية", "description" => "", "price_cents" => 1000,
              "photo_url" => "https://cdn.dorfsys.test/taameya.jpg", "is_available" => false,
              "variants" => [], "option_groups" => [] },
            {
              "id" => 41, "name" => "شاورما فراخ", "description" => "", "price_cents" => 4500, "photo_url" => nil,
              "is_available" => true,
              "variants" => [
                { "id" => 6, "name" => "Regular", "name_ar" => "عادي", "price_cents" => 4500, "is_available" => true },
                { "id" => 7, "name" => "Large", "name_ar" => "كبير", "price_cents" => 6000, "is_available" => false }
              ],
              "option_groups" => [
                { "id" => 12, "name" => "إضافات", "required" => false, "max_choices" => 3,
                  "options" => [
                    { "id" => 90, "name" => "جبنة", "price_delta_cents" => 500, "is_available" => true },
                    { "id" => 91, "name" => "بطاطس", "price_delta_cents" => 700, "is_available" => false }
                  ] }
              ]
            }
          ]
        }
      ]
    }
  end

  def initialize
    @restaurants = {}
    @menus = {}
    @failures = []
    @down = false
    @requests = []
  end

  def enabled? = true

  # Adds (or replaces) a restaurant opted in to Aghour. Any other contract field can be overridden.
  def add_restaurant(slug:, open_now: true, accepting_orders: true, menu: nil, **fields)
    @restaurants[slug] = {
      "slug" => slug,
      "name" => slug.titleize,
      "name_ar" => "مطعم #{slug}",
      "logo_url" => nil,
      "contact_phone" => "01012345678",
      "opening_hours" => {},
      "open_now" => open_now,
      "accepting_orders" => accepting_orders,
      "delivery_fee_cents" => 1000,
      "service_fee_cents" => 0
    }.merge(fields.transform_keys(&:to_s))
    @menus[slug] = menu || self.class.sample_menu(slug)
    @restaurants[slug]
  end

  def remove_restaurant(slug)
    @restaurants.delete(slug)
    @menus.delete(slug)
  end

  def go_down!
    @down = true
  end

  def come_back!
    @down = false
  end

  # The next call (or the next call to `on`, e.g. :menu) raises error.
  def fail_next_with(error, on: nil)
    @failures << [ error, on ]
  end

  def restaurants
    call(:restaurants)
    @restaurants.values.map(&:deep_dup)
  end

  def menu(slug, etag: nil)
    call(:menu, slug)
    raise Dorfsys::NotFound.new("not found", status: 404, code: "not_found") unless @menus.key?(slug)

    data = @menus.fetch(slug)
    current = %("#{Digest::SHA256.hexdigest(data.to_json).first(16)}")
    return Dorfsys::Menu.not_modified(current) if etag == current

    Dorfsys::Menu.new(data: data.deep_dup, etag: current)
  end

  private

  def call(name, *arguments)
    @requests << [ name, *arguments ]
    raise Dorfsys::Unavailable, "DorfSys is down (FakeDorfsys)" if @down

    index = @failures.index { |_, on| on.nil? || on == name }
    raise @failures.delete_at(index).first if index
  end
end

RSpec.configure do |config|
  config.around do |example|
    Dorfsys.client = FakeDorfsys.new
    example.run
  ensure
    Dorfsys.reset!
  end
end
