class AddFlagAndSearchToListings < ActiveRecord::Migration[8.1]
  def change
    add_column :listings, :flagged_at, :datetime

    # Must match Listing::SEARCH_TEXT exactly, or the planner will not use it.
    add_index :listings, "translate(lower(((title)::text || ' '::text) || COALESCE(description, ''::text)), 'أإآٱةىًٌٍَُِّْـ'::text, 'ااااهي'::text) gin_trgm_ops",
              using: :gin, name: "index_listings_on_search_text_trigram"
  end
end
