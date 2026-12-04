namespace :marketplace do
  desc "Expire marketplace listings past expires_at and send the 3-day reminders (run daily)"
  task expire_listings: :environment do
    result = ListingExpiryJob.perform_now
    puts "Expired #{result[:expired]} listing(s), sent #{result[:reminded]} reminder(s)"
  end
end
