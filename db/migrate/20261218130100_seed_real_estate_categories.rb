# The real estate section (عقارات وأراضي), its five sub-types and their attribute definitions.
# Production does not re-run the seeds, so they ship with the schema. RealEstate::Catalog.sync! is
# idempotent (the seeds call it too).
class SeedRealEstateCategories < ActiveRecord::Migration[8.1]
  def up
    ListingCategory.reset_column_information
    ListingAttributeDefinition.reset_column_information
    RealEstate::Catalog.sync!
  end

  def down
    # The categories may hold listings by then; leave them to the dashboard.
  end
end
