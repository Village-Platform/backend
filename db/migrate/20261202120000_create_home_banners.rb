class CreateHomeBanners < ActiveRecord::Migration[8.1]
  def change
    create_table :home_banners do |t|
      t.string :title, null: false
      t.text :description
      t.boolean :active, null: false, default: true
      t.integer :position, null: false, default: 0
      t.string :destination

      t.timestamps
    end

    add_index :home_banners, [ :active, :position ]
  end
end
