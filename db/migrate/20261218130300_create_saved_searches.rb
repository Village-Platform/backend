# نبهني: saved real estate searches that push when a match is approved (SavedSearch).
class CreateSavedSearches < ActiveRecord::Migration[8.1]
  def change
    create_table :saved_searches do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :category, null: false, foreign_key: { to_table: :listing_categories }
      t.string :label, null: false
      t.jsonb :filters, null: false, default: {}
      t.boolean :is_enabled, null: false, default: true
      t.datetime :last_opened_at
      t.datetime :last_notified_at
      t.datetime :pending_since
      t.timestamps
    end
    add_index :saved_searches, %i[ user_id created_at ]
    add_index :saved_searches, :category_id, where: "is_enabled", name: "index_saved_searches_enabled_on_category_id"

    # Saved searches match a listing once, on its first approval; approved_at moves on every re-review.
    add_column :listings, :first_approved_at, :datetime
    up_only { execute "UPDATE listings SET first_approved_at = approved_at WHERE approved_at IS NOT NULL" }
  end
end
