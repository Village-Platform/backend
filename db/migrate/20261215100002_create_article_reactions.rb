# One reaction per user and article (like / love / pray), changed in place.
class CreateArticleReactions < ActiveRecord::Migration[8.1]
  def change
    create_table :article_reactions do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :article, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :kind, null: false
      t.timestamps
    end
    add_index :article_reactions, %i[ user_id article_id ], unique: true
    # Per-page counts group by article and kind.
    add_index :article_reactions, %i[ article_id kind ]
  end
end
