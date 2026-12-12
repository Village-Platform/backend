class CreateListings < ActiveRecord::Migration[8.1]
  def change
    create_table :listings do |t|
      # Covered by the (owner_id, status) index below.
      t.references :owner, null: false, foreign_key: { to_table: :users }, index: false
      t.references :category, null: false, foreign_key: { to_table: :listing_categories }
      t.string :title, null: false
      t.text :description
      t.integer :price
      t.integer :price_type, null: false
      t.integer :condition, null: false
      t.string :location_note
      t.integer :status, null: false, default: 0
      t.text :rejection_reason
      t.references :reviewed_by, foreign_key: { to_table: :users }, index: false
      t.datetime :reviewed_at
      t.datetime :approved_at
      t.datetime :expires_at
      t.datetime :sold_at
      t.datetime :deleted_at

      t.timestamps
    end

    # The market (active, by category, newest first) and "my listings" (an owner's, by status).
    add_index :listings, %i[ status category_id created_at ]
    add_index :listings, %i[ owner_id status ]

    # A free item has no price; any other has a positive one. Listing validates the same rule.
    add_check_constraint :listings, "(price_type = 2 AND price IS NULL) OR (price_type <> 2 AND price > 0)",
                         name: "listings_price_matches_price_type"
  end
end
