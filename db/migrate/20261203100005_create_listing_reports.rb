class CreateListingReports < ActiveRecord::Migration[8.1]
  def change
    create_table :listing_reports do |t|
      # Covered by the unique (listing_id, reporter_id) index below.
      t.references :listing, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :reporter, null: false, foreign_key: { to_table: :users }
      t.integer :reason, null: false
      t.text :note
      t.datetime :created_at, null: false
    end

    add_index :listing_reports, %i[ listing_id reporter_id ], unique: true
  end
end
