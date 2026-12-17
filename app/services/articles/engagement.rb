module Articles
  # What the apps show under each article: reaction counts, the user's own reaction (Reactions::Summary)
  # and whether they saved it (Favorite). Loaded for a whole page in three queries (not one per
  # article), then handed to ArticleSerializer as `engagement:`.
  class Engagement
    def self.load(articles, user)
      new(Array(articles), user)
    end

    def initialize(articles, user)
      @reactions = Reactions::Summary.load(articles, user)
      @favorites = Favorite.ids_for(user, articles)
    end

    def reactions(id) = @reactions.counts(id)
    def my_reaction(id) = @reactions.mine(id)
    def favorite?(id) = @favorites.include?(id)
  end
end
