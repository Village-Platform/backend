module Firms
  # Edits a firm, and decides whether the edit needs review:
  # - an owner's edit of a rejected firm resubmits it (pending again, the old reason cleared).
  # Every other edit keeps the status: an owner's edit of an active firm stays published. A firm
  # that turns pending notifies the reviewers; one a super admin's edit turns active notifies its owner.
  #
  # A new image (`image:`, one uploaded file) counts as an edit, as does a change of hours.
  class Update
    def self.call(firm:, editor:, attributes: {}, image: nil) = new(firm:, editor:, attributes:, image:).call

    def initialize(firm:, editor:, attributes:, image:)
      @firm = firm
      @editor = editor
      @attributes = attributes
      @image = image
    end

    def call
      submitted = false
      # with_lock reloads the row, so the attributes are assigned inside it: an approval saved at
      # the same moment is either seen here or waits for this save, never overwritten.
      @firm.with_lock do
        attributes = @attributes.dup
        hours = HoursInput.extract!(attributes)
        featured = attributes.delete(:is_featured) { attributes.delete("is_featured") }
        @firm.assign_attributes(attributes)
        @firm.featured = ActiveModel::Type::Boolean.new.cast(featured) unless featured.nil?
        # Changed hours are an edit like any other: they may send the firm back to review.
        @hours_changed = hours&.apply(@firm) || false
        if (submitted = needs_review?)
          @firm.status = :pending
          @firm.rejection_reason = nil
        end
        # Attached after the status is set: on an unchanged record attach saves at once, and the
        # save! below re-raises its validation errors (type, size, at most ImageAttachments::MAX).
        @firm.attachments.attach(@image) if @image
        @firm.save!
      end
      notify_reviewers if submitted
      Firms::NotifyActivated.call(firm: @firm, editor: @editor)
      @firm
    end

    private

    def needs_review?
      return false if @editor.reviewer? || !(@firm.changed? || @image || @hours_changed)

      @firm.rejected?
    end

    def notify_reviewers
      Submissions::NotifyReviewers.call(record: @firm, kind: :firm_submitted, screen: "firm", author: @firm.owner, name: @firm.name)
    end
  end
end
