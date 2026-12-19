module SavedSearches
  # Tells a saved search's owner about a newly approved listing that matches it, at most one push
  # per search per MarketSettings.saved_search_push_gap:
  #
  # - outside the gap: a push for this listing now ("إعلان جديد يناسب تنبيه «…»: …");
  # - inside it: the match waits (pending_since) and SavedSearchDigestJob sends one push when the
  #   gap is over, for everything that matched meanwhile ("٣ إعلانات جديدة تناسب تنبيه «…»").
  #
  # The search row is locked, so two approvals at once cannot both push. Every push has a dedupe
  # key, so a retried job sends nothing twice.
  module Notify
    module_function

    def call(search, listing)
      search.with_lock do
        next if Notification.exists?(dedupe_key: listing_key(search, listing))

        if inside_gap?(search)
          next if search.pending_since

          search.update!(pending_since: listing.first_approved_at || Time.current)
          SavedSearchDigestJob.set(wait_until: search.last_notified_at + MarketSettings.saved_search_push_gap).perform_later(search.id)
        elsif search.pending_since
          flush(search) # a digest that ran late: this match goes out with the ones waiting
        else
          push_one(search, listing)
        end
      end
    end

    # The matches waiting since pending_since, in one push (or none if they left the market).
    def digest(search)
      search.with_lock do
        next if search.pending_since.nil?
        next SavedSearchDigestJob.set(wait_until: search.last_notified_at + MarketSettings.saved_search_push_gap).perform_later(search.id) if inside_gap?(search)

        flush(search)
      end
    end

    def inside_gap?(search) = search.last_notified_at.present? && search.last_notified_at > MarketSettings.saved_search_push_gap.ago

    def flush(search)
      matches = search.listings.where(first_approved_at: search.pending_since..).where.not(owner_id: search.user_id)
      count = matches.count
      if count == 1
        push_one(search, matches.first)
      elsif count > 1
        notify(search, :saved_search_matches, "saved_search:#{search.id}:digest:#{search.pending_since.to_i}",
               count: count_text(count))
      end
      search.update!(pending_since: nil, last_notified_at: count.positive? ? Time.current : search.last_notified_at)
    end

    def push_one(search, listing)
      notify(search, :saved_search_match, listing_key(search, listing), name: listing.display_title)
      search.update!(last_notified_at: Time.current, pending_since: nil)
    end

    def listing_key(search, listing) = "saved_search:#{search.id}:listing:#{listing.id}"

    def notify(search, kind, dedupe_key, **interpolations)
      Notifier.notify(
        user: search.user,
        kind:,
        dedupe_key:,
        data: { saved_search_id: search.id, type: "saved_search" },
        destination: Notifications::Destination.new(screen: "saved_search", id: search.id),
        label: search.label,
        **interpolations
      )
    end

    # "إعلانين جداد", "٣ إعلانات جديدة", "١١ إعلان جديد".
    def count_text(count)
      case count
      when 2 then "إعلانين جداد"
      when 3..10 then "#{ArabicText.digits(count)} إعلانات جديدة"
      else "#{ArabicText.digits(count)} إعلان جديد"
      end
    end
  end
end
