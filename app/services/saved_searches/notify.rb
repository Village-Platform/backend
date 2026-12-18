module SavedSearches
  # Tells a saved search's owner about a newly approved listing that matches it, at most one push
  # per search per SavedSearch::PUSH_GAP:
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
        if search.last_notified_at.nil? || search.last_notified_at <= SavedSearch::PUSH_GAP.ago
          push_one(search, listing)
        elsif search.pending_since.nil?
          search.update!(pending_since: listing.approved_at || Time.current)
          SavedSearchDigestJob.set(wait_until: search.last_notified_at + SavedSearch::PUSH_GAP).perform_later(search.id)
        end
      end
    end

    # The matches waiting since pending_since, in one push (or none if they left the market).
    def digest(search)
      search.with_lock do
        next if search.pending_since.nil?

        if search.last_notified_at && search.last_notified_at > SavedSearch::PUSH_GAP.ago
          next SavedSearchDigestJob.set(wait_until: search.last_notified_at + SavedSearch::PUSH_GAP).perform_later(search.id)
        end

        matches = search.listings.where(approved_at: search.pending_since..).where.not(owner_id: search.user_id)
        count = matches.count
        if count == 1
          push_one(search, matches.first)
        elsif count > 1
          notify(search, :saved_search_matches, "saved_search:#{search.id}:digest:#{search.pending_since.to_i}",
                 count: count_text(count))
        end
        search.update!(pending_since: nil, last_notified_at: count.positive? ? Time.current : search.last_notified_at)
      end
    end

    def push_one(search, listing)
      notify(search, :saved_search_match, "saved_search:#{search.id}:listing:#{listing.id}", name: listing.display_title)
      search.update!(last_notified_at: Time.current, pending_since: nil)
    end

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
