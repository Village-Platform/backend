class CreateFirmAdvertisements < ActiveRecord::Migration[8.1]
  def change
    create_table :firm_advertisements do |t|
      t.references :firm, null: false, foreign_key: true
      t.boolean :active, null: false, default: true
      t.integer :position, null: false, default: 0

      t.timestamps
    end

    add_index :firm_advertisements, [ :active, :position ]
    add_index :firm_advertisements, :firm_id, unique: true, where: "active = TRUE",
              name: "index_active_firm_advertisements_on_firm_id"
  end
end
