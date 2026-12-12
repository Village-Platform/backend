class CreateFirmHours < ActiveRecord::Migration[8.1]
  def change
    create_table :firm_hours do |t|
      t.references :firm, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :day_of_week, null: false
      t.integer :opens_minute
      t.integer :closes_minute
      t.boolean :closed, null: false, default: false

      t.timestamps
    end

    add_index :firm_hours, %i[ firm_id day_of_week ]
    add_check_constraint :firm_hours, "day_of_week BETWEEN 0 AND 6", name: "firm_hours_day_of_week_range"
    add_check_constraint :firm_hours,
                         "closed OR (opens_minute BETWEEN 0 AND 1439 AND closes_minute BETWEEN 0 AND 1439)",
                         name: "firm_hours_minutes_range"

    change_table :firms, bulk: true do |t|
      t.boolean :open_24h, null: false, default: false
      t.string :hours_note
      t.boolean :featured, null: false, default: false
    end
    add_index :firms, :featured, where: "featured"

    add_index :firms, "translate(lower((name)::text), 'أإآٱةىًٌٍَُِّْـ'::text, 'ااااهي'::text) gin_trgm_ops",
              using: :gin, name: "index_firms_on_search_name_trigram"
  end
end
