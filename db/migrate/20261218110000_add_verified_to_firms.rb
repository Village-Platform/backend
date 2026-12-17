# The verified badge for places, like users.verified: granted and removed by super admins only.
class AddVerifiedToFirms < ActiveRecord::Migration[8.1]
  def change
    add_column :firms, :verified, :boolean, default: false, null: false
  end
end
