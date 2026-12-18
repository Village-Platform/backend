namespace :marketplace do
  desc "Expire marketplace listings past expires_at and send the 3-day reminders (run daily)"
  task expire_listings: :environment do
    result = ListingExpiryJob.perform_now
    puts "Expired #{result[:expired]} listing(s), sent #{result[:reminded]} reminder(s), " \
         "expired #{result[:wanted_expired]} wanted request(s)"
  end

  # Idempotent: creates what is missing and updates labels, options and limits in place.
  desc "Create or update the real estate section, its sub-types and their attributes"
  task sync_real_estate: :environment do
    parent = RealEstate::Catalog.sync!
    puts "#{parent.name}: #{parent.children.count} sub-type(s), " \
         "#{ListingAttributeDefinition.where(category: [ parent, *parent.children ]).count} field(s)"
  end
end
