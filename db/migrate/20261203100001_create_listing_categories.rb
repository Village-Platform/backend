class CreateListingCategories < ActiveRecord::Migration[8.1]
  def change
    create_table :listing_categories do |t|
      t.string :name, null: false
      t.string :icon
      t.integer :position, null: false, default: 0
      t.boolean :active, null: false, default: true

      t.timestamps
    end

    add_index :listing_categories, :name, unique: true
    add_index :listing_categories, %i[ active position ]
  end
end
