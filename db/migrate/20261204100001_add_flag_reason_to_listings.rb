class AddFlagReasonToListings < ActiveRecord::Migration[8.1]
  def change
    add_column :listings, :flag_reason, :string
    add_index :listings, :expires_at, where: "status = 1", name: "index_listings_active_on_expires_at"
  end
end
