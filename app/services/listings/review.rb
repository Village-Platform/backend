module Listings
  # A reviewer's decision on a marketplace listing, from the API and the dashboard alike.
  #
  # approve: pending or rejected -> active for Listing#duration from now (60 days for real estate).
  #          Clears the flag, and reports made before it stop counting (Listings::Report counts
  #          from approved_at). A real estate listing is then matched against saved searches, on its
  #          first approval only (first_approved_at).
  # reject:  pending, or active to take it out of the market, -> rejected with a reason the owner
  #          sees; the owner edits it and it comes back for review (Listings::Update).
  # remove:  soft-deletes it, whatever its status, for what must never come back.
  #
  # Approve and reject record who decided and tell the owner after the commit: a failed
  # notification never undoes a decision.
  class Review
    PRESET_REASONS = [ "الصور مش واضحة", "ممنوع بيعه", "السعر أو البيانات غلط", "إعلان مكرر",
                       "معلومات المساحة أو السعر غير منطقية", "إعلان وهمي" ].freeze

    def self.approve(listing:, reviewer:) = new(listing:, reviewer:).approve
    def self.reject(listing:, reviewer:, reason:) = new(listing:, reviewer:).reject(reason)
    def self.remove(listing:, reviewer:) = new(listing:, reviewer:).remove

    def initialize(listing:, reviewer:)
      @listing = listing
      @reviewer = reviewer
    end

    def approve
      now = Time.current
      first_time = nil
      decide(:active, rejection_reason: nil, approved_at: now, expires_at: now + @listing.duration) do
        raise Submissions::ReviewError, "Listing is not waiting for review" unless @listing.pending? || @listing.rejected?

        first_time = @listing.first_approved_at.nil?
        @listing.first_approved_at ||= now
      end
      announce("approved")
      # Only once: an edited listing approved again is not news to the saved searches.
      SavedSearchMatchJob.perform_later(@listing.id) if first_time && @listing.real_estate?
      notify_owner(:listing_approved)
    end

    def reject(reason)
      reason = reason.to_s.strip
      raise ArgumentError, "A rejection needs a reason" if reason.blank?

      decide(:rejected, rejection_reason: reason) do
        raise Submissions::ReviewError, "Listing is not pending or active" unless @listing.pending? || @listing.active?
      end
      announce("rejected", reason)
      notify_owner(:listing_rejected, reason:)
    end

    def remove
      @listing.destroy!
      announce("removed")
      @listing
    end

    private

    def decide(status, **attributes)
      @listing.with_lock do
        yield
        @listing.update!(status:, flagged_at: nil, flag_reason: nil, reviewed_by: @reviewer, reviewed_at: Time.current, **attributes)
      end
      Observability::Metrics.increment(:submissions_reviewed, type: "listing", outcome: status == :active ? "approved" : "rejected")
    end

    def announce(outcome, reason = nil)
      SlackActivity.reviewed(kind: "listing", name: @listing.display_title, outcome:, reviewer: @reviewer, owner: @listing.owner, reason:)
    end

    def notify_owner(kind, **interpolations)
      return @listing if @listing.owner_id == @reviewer.id

      Notifier.notify(
        user: @listing.owner,
        kind:,
        dedupe_key: "listing:#{@listing.id}:#{kind}:#{@listing.reviewed_at.to_i}",
        data: { listing_id: @listing.id, type: "listing_status" },
        destination: Notifications::Destination.new(screen: "my_listing", id: @listing.id),
        name: @listing.display_title,
        **interpolations
      )
      @listing
    rescue StandardError => e
      Rails.logger.error("[Listings::Review] notification failed listing_id=#{@listing.id} #{e.class}: #{e.message}")
      @listing
    end
  end
end
