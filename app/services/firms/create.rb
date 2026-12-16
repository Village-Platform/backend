module Firms
  # Creates a firm for its author. Who the author is decides where it starts: reviewers publish
  # directly (active); everyone else submits it for review (pending) and the reviewers are notified.
  # Firm admins may have any number waiting; other users at most User::MAX_PENDING_SUBMISSIONS.
  class Create
    def self.call(author:, attributes:) = new(author:, attributes:).call

    def initialize(author:, attributes:)
      @author = author
      @attributes = attributes
    end

    def call
      firm = Firm.transaction do
        # The pending cap counts this author's rows; the lock stops two parallel creates passing it.
        @author.lock!
        build.tap(&:save!)
      end
      notify_reviewers(firm) if firm.pending?
      firm
    end

    private

    def build
      attributes = @attributes.dup
      hours = HoursInput.extract!(attributes)
      featured = attributes.delete(:is_featured) { attributes.delete("is_featured") }
      firm = @author.firms.build(attributes)
      firm.featured = ActiveModel::Type::Boolean.new.cast(featured) unless featured.nil?
      hours&.apply(firm)
      if @author.can_publish_directly?
        # A super admin may pick the status (FirmPolicy#permitted_attributes); otherwise it is live.
        firm.status = :active unless @attributes.key?(:status)
      else
        raise Submissions::LimitError, "too_many_pending" if @author.pending_cap_reached?(@author.firms.pending)

        firm.status = :pending
      end
      firm
    end

    def notify_reviewers(firm)
      Submissions::NotifyReviewers.call(record: firm, kind: :firm_submitted, screen: "firm", author: @author, name: firm.name)
    end
  end
end
