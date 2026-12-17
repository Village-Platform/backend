# Comments for any model (Comment::COMMENTABLE_TYPES): articles first; firms and market listings
# can follow without a new table. Flat, live as soon as they are written, soft-deleted.
#
# Reads are always "the live comments of one record, oldest first", so the one partial index
# covers them. Each commentable keeps its own comments_count (counter cache, live ones only).
class CreateComments < ActiveRecord::Migration[8.1]
  def change
    create_table :comments do |t|
      t.references :commentable, polymorphic: true, null: false, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.text :body, null: false
      t.datetime :deleted_at
      t.timestamps
    end
    add_index :comments, %i[ commentable_type commentable_id created_at ],
              where: "deleted_at IS NULL", name: "index_comments_live_by_commentable"

    add_column :articles, :comments_count, :integer, default: 0, null: false
  end
end
