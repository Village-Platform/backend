# Up to MAX images on a firm or an article, shown in the apps under the text (issue #169).
# They are added and removed one at a time (Firms::Update / Articles::Update with `image:`, and the
# *_attachments controllers), so the count check runs under the record's row lock.
#
# A soft delete removes them too: Active Storage's attachments association always destroys with
# the record, and acts_as_paranoid runs the destroy callbacks. A restored record has no images.
module ImageAttachments
  extend ActiveSupport::Concern
  include ImageValidation

  MAX = 5
  MAX_SIZE = 4.megabytes

  included do
    has_many_attached :attachments
    validate :attachments_are_valid, if: -> { attachment_changes.key?("attachments") }
  end

  private

  def attachments_are_valid
    errors.add(:attachments, I18n.t("errors.api.too_many_images", count: MAX)) if attachments.size > MAX
    attachments.each { |attachment| validate_image(:attachments, attachment.blob, max_size: MAX_SIZE, size_label: "4MB") }
  end
end
