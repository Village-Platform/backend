# == Schema Information
#
# Table name: listing_reports
#
#  id          :bigint           not null, primary key
#  note        :text
#  reason      :integer          not null
#  created_at  :datetime         not null
#  listing_id  :bigint           not null
#  reporter_id :bigint           not null
#
# Indexes
#
#  index_listing_reports_on_listing_id_and_reporter_id  (listing_id,reporter_id) UNIQUE
#  index_listing_reports_on_reporter_id                 (reporter_id)
#
# Foreign Keys
#
#  fk_rails_...  (listing_id => listings.id) ON DELETE => cascade
#  fk_rails_...  (reporter_id => users.id)
#
# A user's report of a listing. One per user and listing, enforced by a unique index. Kept when
# the listing is soft-deleted or the reporter deletes their account, for moderation history.
class ListingReport < ApplicationRecord
  # already_closed (اتأجر/اتباع خلاص) and fake (إعلان وهمي) came with real estate.
  enum :reason, { fraud: 0, prohibited: 1, wrong_info: 2, duplicate: 3, other: 4, already_closed: 5, fake: 6 }, validate: true

  belongs_to :listing, inverse_of: :reports, with_deleted: true
  belongs_to :reporter, class_name: "User", inverse_of: :listing_reports, with_deleted: true

  normalizes :note, with: ->(note) { note.strip.presence }

  validates :note, length: { maximum: 500 }
end
