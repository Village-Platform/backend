# A saved search (نبهني) as its owner sees it. `filters` are the market's (Listings::Filter): pass
# them with category_id to GET /listings to show its results. new_matches_count runs one count
# query per search (a user has at most MarketSettings.max_saved_searches).
class SavedSearchSerializer
  def self.render(search)
    {
      id: search.id,
      label: search.label,
      summary: search.summary,
      category: ListingSerializer.category(search.category),
      filters: search.filters,
      is_enabled: search.is_enabled,
      new_matches_count: search.new_matches_count,
      last_opened_at: search.last_opened_at,
      last_notified_at: search.last_notified_at,
      created_at: search.created_at
    }
  end
end
