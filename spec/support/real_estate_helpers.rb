# The real estate section in a spec: RealEstate::Catalog.sync! (as the seeds and the data migration
# run it), then a sub-type by key.
module RealEstateHelpers
  def real_estate_category(key = "real_estate")
    RealEstate::Catalog.sync! unless ListingCategory.exists?(key: "real_estate")
    ListingCategory.find_by!(key:)
  end
end

RSpec.configure { |config| config.include RealEstateHelpers }
