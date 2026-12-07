class AddFacebookUrlToFirms < ActiveRecord::Migration[8.1]
  def change
    add_column :firms, :facebook_url, :string
  end
end
