# Run once a day at 03:00 Cairo (deploy/k8s/cron.yaml), or by hand:
# bin/rails marketplace:expire_listings
#
# - an active listing whose expires_at is within REMIND_BEFORE gets one "listing_expiring" push;
# - an active listing whose expires_at has passed turns expired and gets one "listing_expired" push;
# - an active wanted request (طلبات الشراء والإيجار) whose expires_at has passed turns expired, without a push.
#
# Once per expiry cycle: the dedupe keys carry expires_at, and approving or renewing a listing sets
# a new one, so the next cycle reminds again. Running the job twice sends nothing new. The market
# hides a listing the moment expires_at passes (Listing.visible); this job only records it.
class ListingExpiryJob < ApplicationJob
  queue_as :default

  REMIND_BEFORE = 3.days
  BATCH_SIZE = 500

  def perform
    now = Time.current
    reminded = send_reminders(now)
    expired = expire(now)
    wanted_expired = WantedRequest.active.where(expires_at: ...now).update_all(status: WantedRequest.statuses[:expired], updated_at: now)
    Rails.logger.info("[ListingExpiryJob] expired=#{expired} reminded=#{reminded} wanted_expired=#{wanted_expired}")
    SlackActivity.listings_expired(expired:, reminded:, wanted_expired:)
    { expired:, reminded:, wanted_expired: }
  end

  private

  def send_reminders(now)
    sent = 0
    Listing.active.where(expires_at: now..(now + REMIND_BEFORE)).includes(:owner)
           .find_each(batch_size: BATCH_SIZE) do |listing|
      sent += 1 if notify(listing, :listing_expiring)
    end
    sent
  end

  # One UPDATE per batch. The rows are locked and re-checked first, so a listing the owner closed
  # or edited in the meantime is left alone, and only the rows this run expired are notified.
  def expire(now)
    count = 0
    Listing.active.where(expires_at: ...now).in_batches(of: BATCH_SIZE) do |batch|
      ids = Listing.transaction do
        locked = Listing.where(id: batch.select(:id)).active.where(expires_at: ...now).lock.pluck(:id)
        Listing.where(id: locked).update_all(status: Listing.statuses[:expired], updated_at: now)
        locked
      end

      Listing.where(id: ids).includes(:owner).each do |listing|
        count += 1
        notify(listing, :listing_expired)
      end
    end
    count
  end

  def notify(listing, kind)
    Notifier.notify(
      user: listing.owner,
      kind:,
      dedupe_key: "listing:#{listing.id}:#{kind}:#{listing.expires_at.to_i}",
      data: { listing_id: listing.id, type: "listing_status" },
      destination: Notifications::Destination.new(screen: "my_listing", id: listing.id),
      name: listing.display_title
    )
  rescue StandardError => e
    Rails.logger.error("[ListingExpiryJob] #{kind} failed listing_id=#{listing.id} #{e.class}: #{e.message}")
    nil
  end
end
