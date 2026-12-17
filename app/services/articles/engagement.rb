module Articles
  # What the apps show under each article: reaction counts, the user's own reaction and whether
  # they saved it (Favorite). Loaded for a whole page in three queries (not one per article), then handed to
  # ArticleSerializer as `engagement:`.
  class Engagement
    EMPTY_COUNTS = ArticleReaction.kinds.keys.index_with(0).freeze

    def self.load(articles, user)
      new(Array(articles).map(&:id), user)
    end

    def initialize(ids, user)
      @counts = Hash.new { |h, k| h[k] = EMPTY_COUNTS.dup }
      ArticleReaction.where(article_id: ids).group(:article_id, :kind).count.each do |(article_id, kind), n|
        @counts[article_id][kind] = n
      end
      @mine = user ? ArticleReaction.where(user:, article_id: ids).pluck(:article_id, :kind).to_h : {}
      @favorites = user ? Favorite.where(user:, favoritable_type: "Article", favoritable_id: ids).pluck(:favoritable_id).to_set : Set.new
    end

    def reactions(id) = @counts.key?(id) ? @counts[id] : EMPTY_COUNTS
    def my_reaction(id) = @mine[id]
    def favorite?(id) = @favorites.include?(id)
  end
end
