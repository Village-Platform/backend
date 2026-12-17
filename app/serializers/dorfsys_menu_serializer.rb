# GET /api/v1/firms/:id/menu: a DorfSys menu (docs/partner-api.md) for the app. Copies only the
# contract's fields, so a field DorfSys adds reaches the app only when we choose to serve it.
# Prices are piastres (EGP x 100), set by DorfSys; the app shows them and never sends them back.
# Unavailable items, sizes and extras are included with `is_available: false`, for the app to grey
# out; DorfSys may leave the field out when it is true.
class DorfsysMenuSerializer
  def self.render(firm:, restaurant:, menu:)
    {
      firm_id: firm.id,
      open_now: restaurant["open_now"] == true,
      accepting_orders: restaurant["accepting_orders"] == true,
      delivery_fee_cents: restaurant["delivery_fee_cents"],
      service_fee_cents: restaurant["service_fee_cents"],
      categories: Array(menu["categories"]).map { render_category(_1) }
    }
  end

  def self.render_category(category)
    { id: category["id"], name: category["name"], items: Array(category["items"]).map { render_item(_1) } }
  end

  def self.render_item(item)
    {
      id: item["id"],
      name: item["name"],
      description: item["description"],
      price_cents: item["price_cents"],
      photo_url: item["photo_url"],
      is_available: available?(item),
      variants: Array(item["variants"]).map { _1.slice("id", "name", "name_ar", "price_cents").merge("is_available" => available?(_1)) },
      option_groups: Array(item["option_groups"]).map { render_option_group(_1) }
    }
  end

  def self.render_option_group(group)
    {
      id: group["id"],
      name: group["name"],
      required: group["required"] == true,
      max_choices: group["max_choices"],
      options: Array(group["options"]).map { _1.slice("id", "name", "price_delta_cents").merge("is_available" => available?(_1)) }
    }
  end

  def self.available?(entry) = entry["is_available"] != false
end
