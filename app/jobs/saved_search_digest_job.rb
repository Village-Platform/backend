# Sends one push for the matches a saved search collected while its push gap ran
# (SavedSearches::Notify.digest). Scheduled by SavedSearches::Notify for the end of the gap.
class SavedSearchDigestJob < ApplicationJob
  queue_as :default

  def perform(saved_search_id)
    search = SavedSearch.find_by(id: saved_search_id)
    SavedSearches::Notify.digest(search) if search&.is_enabled
  end
end
