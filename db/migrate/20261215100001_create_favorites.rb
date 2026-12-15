# Favorites for any model (Favorite::FAVORITABLE_TYPES): market listings, firms and articles in one
# table. The listing favorites move in from listing_favorites, which is dropped; the API keeps the
# same endpoints and payloads, so shipped apps see no change.
#
# Reads are "does this user favour these ids" (the unique index, user first) and "this user's
# favorites of one type, latest first" (the same index, then created_at from the rows).
class CreateFavorites < ActiveRecord::Migration[8.1]
  def up
    create_table :favorites do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :favoritable, polymorphic: true, null: false, index: false
      t.datetime :created_at, null: false
    end
    add_index :favorites, %i[ user_id favoritable_type favoritable_id ], unique: true,
                                                                         name: "index_favorites_uniqueness"
    add_index :favorites, %i[ favoritable_type favoritable_id ]

    execute <<~SQL
      INSERT INTO favorites (user_id, favoritable_type, favoritable_id, created_at)
      SELECT user_id, 'Listing', listing_id, created_at FROM listing_favorites
    SQL
    drop_table :listing_favorites
  end

  def down
    create_table :listing_favorites do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :listing, null: false, foreign_key: { on_delete: :cascade }
      t.datetime :created_at, null: false
    end
    add_index :listing_favorites, %i[ user_id listing_id ], unique: true
    execute <<~SQL
      INSERT INTO listing_favorites (user_id, listing_id, created_at)
      SELECT f.user_id, f.favoritable_id, f.created_at FROM favorites f
      JOIN listings l ON l.id = f.favoritable_id WHERE f.favoritable_type = 'Listing'
    SQL
    drop_table :favorites
  end
end
