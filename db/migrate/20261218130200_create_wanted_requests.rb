# مطلوب: what residents are looking for in the real estate section (WantedRequest).
class CreateWantedRequests < ActiveRecord::Migration[8.1]
  def change
    create_table :wanted_requests do |t|
      t.references :owner, null: false, foreign_key: { to_table: :users }, index: false
      t.references :category, null: false, foreign_key: { to_table: :listing_categories }
      t.integer :deal_type, null: false
      t.string :title, null: false
      t.text :details
      t.bigint :budget_max
      t.decimal :area_min_m2, precision: 14, scale: 2
      t.decimal :area_max_m2, precision: 14, scale: 2
      t.jsonb :specs, null: false, default: {}
      t.integer :status, null: false, default: 0
      t.text :rejection_reason
      t.references :reviewed_by, foreign_key: { to_table: :users }, index: false
      t.datetime :reviewed_at
      t.datetime :approved_at
      t.datetime :expires_at
      t.datetime :closed_at
      t.timestamps
    end
    add_index :wanted_requests, %i[ owner_id status ]
    add_index :wanted_requests, %i[ status category_id created_at ]
    add_index :wanted_requests, :expires_at, where: "status = 1", name: "index_wanted_requests_active_on_expires_at"
  end
end
