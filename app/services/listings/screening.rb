module Listings
  # Flags a listing whose title or description names a blocked item (MarketSettings.blocked_words) for
  # the reviewers, without rejecting it: flagged_at and flag_reason are set, and an active listing
  # goes back to pending, out of the market until a reviewer looks. Call it before the save of a
  # create or an edit; the reviewer's decision clears the flag (Listings::Review).
  module Screening
    def self.call(listing)
      return unless listing.new_record? || listing.will_save_change_to_title? || listing.will_save_change_to_description?

      words = listing.blocked_words
      return if words.empty?

      listing.flagged_at = Time.current
      listing.flag_reason = "كلمات ممنوعة: #{words.join('، ')}"
      listing.status = :pending if listing.active?
    end
  end
end
