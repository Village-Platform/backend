# A user's reaction to an article. One per user and article (unique index); reacting again with
# another kind changes it in place (Articles::React).
# == Schema Information
#
# Table name: article_reactions
#
#  id         :bigint           not null, primary key
#  kind       :integer          not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  article_id :bigint           not null
#  user_id    :bigint           not null
#
# Indexes
#
#  index_article_reactions_on_article_id_and_kind     (article_id,kind)
#  index_article_reactions_on_user_id_and_article_id  (user_id,article_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (article_id => articles.id) ON DELETE => cascade
#  fk_rails_...  (user_id => users.id) ON DELETE => cascade
#
class ArticleReaction < ApplicationRecord
  # Keys are a contract with the apps (Android's Reaction enum): add new ones, never rename.
  enum :kind, { like: 0, love: 1, pray: 2 }, validate: true

  belongs_to :user, inverse_of: :article_reactions
  belongs_to :article, inverse_of: :reactions
end
