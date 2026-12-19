# The marketplace's own categories (موبايلات وأجهزة … أخرى). They were only in db/seeds.rb, which
# production does not run, so production had عقارات وأراضي alone. Same names, icons and order as the
# seeds; a category that already exists (by name) is left as the dashboard has it.
class SeedMarketplaceCategories < ActiveRecord::Migration[8.1]
  class ListingCategory < ActiveRecord::Base
    self.table_name = "listing_categories"
  end

  CATEGORIES = [
    { name: "موبايلات وأجهزة",     icon: "phones" },
    { name: "أجهزة منزلية",       icon: "appliances" },
    { name: "أثاث",               icon: "furniture" },
    { name: "عربيات وموتوسيكلات", icon: "vehicles" },
    { name: "مواشي وطيور",        icon: "livestock" },
    { name: "مستلزمات زراعية",    icon: "agriculture" },
    { name: "ملابس",              icon: "clothes" },
    { name: "أخرى",               icon: "other" }
  ].freeze

  def up
    ListingCategory.reset_column_information
    created = CATEGORIES.each.with_index(1).count do |attrs, position|
      next false if ListingCategory.where("LOWER(name) = LOWER(?)", attrs[:name]).exists?

      ListingCategory.create!(name: attrs[:name], icon: attrs[:icon], position:, active: true)
      true
    end
    return if created.zero?

    # As in the seeds, real estate comes after them (the apps still show it first, as a section).
    ListingCategory.where(key: "real_estate", parent_id: nil).where(position: ..CATEGORIES.size)
                   .update_all(position: CATEGORIES.size + 1)
  end

  def down
    # The categories may hold listings by then; leave them to the dashboard.
  end
end
