# The DorfSys restaurant a firm takes food orders through (#263, docs/partner-api.md). Nullable: most
# firms aren't restaurants on DorfSys. Unique among live firms only, so a soft-deleted firm doesn't
# keep its restaurant from being linked again. Built concurrently: the running pod keeps serving.
class AddDorfsysSlugToFirms < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_column :firms, :dorfsys_slug, :string
    add_index :firms, :dorfsys_slug, unique: true, algorithm: :concurrently,
                                     where: "dorfsys_slug IS NOT NULL AND deleted_at IS NULL"
  end
end
