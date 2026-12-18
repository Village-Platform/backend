class AddRealEstateToMarketplace < ActiveRecord::Migration[8.1]
  def change
    change_table :listing_categories, bulk: true do |t|
      t.references :parent, foreign_key: { to_table: :listing_categories }, index: true
      t.string :key
    end
    add_index :listing_categories, :key, unique: true, where: "key IS NOT NULL"

    create_table :listing_attribute_definitions do |t|
      t.references :category, null: false, foreign_key: { to_table: :listing_categories, on_delete: :cascade }, index: false
      t.string :key, null: false
      t.string :value_type, null: false
      t.string :label_ar, null: false
      t.string :unit
      t.jsonb :options, null: false, default: []
      t.boolean :required, null: false, default: false
      t.integer :sort_order, null: false, default: 0
      t.decimal :min_value, precision: 14, scale: 2
      t.decimal :max_value, precision: 14, scale: 2
      t.boolean :integer_only, null: false, default: true
      t.integer :deal_type
      t.timestamps
    end
    add_index :listing_attribute_definitions, %i[ category_id key ], unique: true
    add_check_constraint :listing_attribute_definitions,
                         "value_type IN ('number', 'enum', 'multi_enum', 'text', 'bool')", name: "listing_attribute_definitions_value_type"

    change_table :listings, bulk: true do |t|
      t.integer :deal_type
      t.integer :rent_period
      t.integer :advertiser_type
      t.integer :price_unit
      t.boolean :is_inspected, null: false, default: false
      t.string :location_area
      t.jsonb :specs, null: false, default: {}
      t.decimal :area_m2, precision: 14, scale: 2
      t.bigint :total_price
      t.datetime :rented_at
    end
    add_index :listings, %i[ category_id total_price ], where: "status = 1", name: "index_listings_active_on_category_and_total_price"
    # Real estate has no new / used; every other category still requires it (Listing validation).
    change_column_null :listings, :condition, true

    # Every existing listing is priced as a whole; filters and sorting read total_price from now on.
    up_only { execute "UPDATE listings SET total_price = price" }
  end
end
