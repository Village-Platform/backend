class CreateListingImages < ActiveRecord::Migration[8.1]
  def change
    create_table :listing_images do |t|
      t.references :listing, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :position, null: false, default: 0

      t.timestamps
    end

    add_index :listing_images, %i[ listing_id position ]
  end
end
