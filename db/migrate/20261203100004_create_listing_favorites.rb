class CreateListingFavorites < ActiveRecord::Migration[8.1]
  def change
    create_table :listing_favorites do |t|
      # Covered by the unique (user_id, listing_id) index below.
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :listing, null: false, foreign_key: { on_delete: :cascade }
      t.datetime :created_at, null: false
    end

    add_index :listing_favorites, %i[ user_id listing_id ], unique: true
  end
end
