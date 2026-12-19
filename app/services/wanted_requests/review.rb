module WantedRequests
  # A reviewer's decision on a wanted request, from the API and the dashboard alike, as for
  # listings (Listings::Review): approve shows it for MarketSettings.wanted_request_days, reject sends the
  # reason to the requester, remove deletes it. The requester is told after the commit.
  class Review
    PRESET_REASONS = [ "الطلب مش واضح", "مش في قسم العقارات", "معلومات المساحة أو السعر غير منطقية", "إعلان وهمي" ].freeze

    def self.approve(request:, reviewer:) = new(request:, reviewer:).approve
    def self.reject(request:, reviewer:, reason:) = new(request:, reviewer:).reject(reason)
    def self.remove(request:, reviewer:) = new(request:, reviewer:).remove

    def initialize(request:, reviewer:)
      @request = request
      @reviewer = reviewer
    end

    def approve
      now = Time.current
      decide(:active, rejection_reason: nil, approved_at: now, expires_at: now + MarketSettings.wanted_request_duration) do
        raise Submissions::ReviewError, "Wanted request is not waiting for review" unless @request.pending? || @request.rejected?
      end
      announce("approved")
      notify_owner(:wanted_request_approved, days: ArabicText.digits(MarketSettings.wanted_request_days))
    end

    def reject(reason)
      reason = reason.to_s.strip
      raise ArgumentError, "A rejection needs a reason" if reason.blank?

      decide(:rejected, rejection_reason: reason) do
        raise Submissions::ReviewError, "Wanted request is not pending or active" unless @request.pending? || @request.active?
      end
      announce("rejected", reason)
      notify_owner(:wanted_request_rejected, reason:)
    end

    def remove
      @request.destroy!
      announce("removed")
      @request
    end

    private

    def decide(status, **attributes)
      @request.with_lock do
        yield
        @request.update!(status:, reviewed_by: @reviewer, reviewed_at: Time.current, **attributes)
      end
      Observability::Metrics.increment(:submissions_reviewed, type: "wanted_request", outcome: status == :active ? "approved" : "rejected")
    end

    def announce(outcome, reason = nil)
      SlackActivity.reviewed(kind: "wanted_request", name: @request.title, outcome:, reviewer: @reviewer, owner: @request.owner, reason:)
    end

    def notify_owner(kind, **interpolations)
      return @request if @request.owner_id == @reviewer.id

      Notifier.notify(
        user: @request.owner,
        kind:,
        dedupe_key: "wanted_request:#{@request.id}:#{kind}:#{@request.reviewed_at.to_i}",
        data: { wanted_request_id: @request.id, type: "wanted_request_status" },
        destination: Notifications::Destination.new(screen: "my_wanted_request", id: @request.id),
        name: @request.title,
        **interpolations
      )
      @request
    rescue StandardError => e
      Rails.logger.error("[WantedRequests::Review] notification failed id=#{@request.id} #{e.class}: #{e.message}")
      @request
    end
  end
end
