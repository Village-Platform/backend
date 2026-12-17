# Titles become optional on articles and listings: the apps fall back to the body / description.
# Dropping NOT NULL takes a brief lock and rewrites nothing.
#
# The listing search index concatenated the title, so a listing without one would drop out of
# search (NULL || anything is NULL). It is rebuilt over COALESCE(title, ''), which must match
# Listing::SEARCH_TEXT exactly or the planner will not use it. The listings table is small.
class MakeArticleAndListingTitlesOptional < ActiveRecord::Migration[8.1]
  OLD_SEARCH = "translate(lower(((title)::text || ' '::text) || COALESCE(description, ''::text)), " \
               "'أإآٱةىًٌٍَُِّْـ'::text, 'ااااهي'::text) gin_trgm_ops".freeze
  NEW_SEARCH = "translate(lower((COALESCE(title, ''::character varying)::text || ' '::text) || COALESCE(description, ''::text)), " \
               "'أإآٱةىًٌٍَُِّْـ'::text, 'ااااهي'::text) gin_trgm_ops".freeze
  INDEX = "index_listings_on_search_text_trigram".freeze

  def up
    change_column_null :articles, :title, true
    change_column_null :listings, :title, true
    remove_index :listings, name: INDEX
    add_index :listings, NEW_SEARCH, using: :gin, name: INDEX
  end

  def down
    remove_index :listings, name: INDEX
    add_index :listings, OLD_SEARCH, using: :gin, name: INDEX
    change_column_null :listings, :title, false
    change_column_null :articles, :title, false
  end
end
