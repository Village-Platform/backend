module Home
  # Everything the app's home screen shows, for GET /api/v1/home. The sections are the same for
  # every caller, so they are built once and cached for CACHE_TTL; only `user` is per request.
  # Each section is one or two queries with its associations preloaded.
  module Feed
    CACHE_KEY = "home/feed/v2".freeze
    CACHE_TTL = 60.seconds
    NEWS_ITEMS = 2
    MARKET_ITEMS = 6
    FEATURED_FIRMS = 5
    EXCERPT_LENGTH = 140
    # The label old app versions show on the home cards; "deaths" reads in the singular there.
    TYPE_LABELS = { "news" => "خبر", "announcement" => "إعلان", "article" => "مقال", "deaths" => "وفاة" }.freeze

    module_function

    def call(user:, real_estate: true)
      { user: user && user_section(user) }.merge(shared(real_estate:))
    end

    def shared(real_estate: true)
      Rails.cache.fetch([ CACHE_KEY, real_estate ? "with_real_estate" : "without_real_estate" ], expires_in: CACHE_TTL) do
        {
          categories: categories,
          latest_news: latest_news,
          new_in_market: new_in_market(real_estate:),
          featured_businesses: featured_businesses,
          emergency_numbers: emergency_numbers
        }.as_json
      end
    end

    def user_section(user)
      first_name = user.first_name
      {
        id: user.id,
        first_name:,
        avatar_initial: first_name[0],
        avatar_url: (AttachmentSerializer.path(user.avatar) if user.avatar.attached?),
        unread_notifications_count: user.notifications.unread.count
      }
    end

    def categories
      Category.active.ordered.with_attached_icon_image.map { CategorySerializer.render(_1) }
    end

    def latest_news
      top, *rest = Article.published.latest_first.includes(attachments_attachments: :blob, author: { avatar_attachment: :blob }).limit(NEWS_ITEMS + 1).to_a
      return { featured: nil, items: [] } unless top

      {
        featured: ArticleSerializer.render(top).merge(type_label: TYPE_LABELS[top.kind]),
        items: rest.map { short_article(_1) }
      }
    end

    def short_article(article)
      cover = article.attachments.first
      {
        id: article.id,
        # Optional ("" without one, never null for shipped apps); the apps then lead with the excerpt.
        title: article.title.to_s,
        kind: article.kind,
        type_label: TYPE_LABELS[article.kind],
        excerpt: article.body.to_s.squish.truncate(EXCERPT_LENGTH),
        author: PublicUserSerializer.summary(article.author),
        comments_count: article.comments_count,
        cover_url: cover && AttachmentSerializer.path(cover),
        published_at: article.published_at
      }
    end

    def new_in_market(real_estate: true)
      scope = real_estate ? Listing.visible : Listing.visible.without_real_estate
      scope.latest_first.includes(*Listing::SERIALIZER_INCLUDES).limit(MARKET_ITEMS).map do |listing|
        cover = listing.images.first
        {
          id: listing.id,
          title: listing.title.to_s,
          cover_thumb_url: cover && ListingSerializer.variant_path(cover, :thumb),
          price: listing.price,
          price_type: listing.price_type,
          price_text: listing.price_text,
          created_at: listing.created_at,
          # Real estate only: price is then per unit, and price_text the one to show.
          deal_type: listing.deal_type
        }
      end
    end

    # A random few of the featured firms, so each gets its turn; the pick holds for CACHE_TTL.
    def featured_businesses
      Firm.visible.featured.reorder(Arel.sql("RANDOM()")).limit(FEATURED_FIRMS)
          .includes(:hours, category: { icon_image_attachment: :blob }, attachments_attachments: :blob,
                    owner: { avatar_attachment: :blob })
          .map { FirmSerializer.render(_1) }
    end

    # The Home shortcuts: id, name and number as the shipped apps read them, plus icon and the short
    # label for newer ones. The whole directory is GET /api/v1/emergency_numbers.
    def emergency_numbers
      EmergencyNumber.on_home.ordered.map { { id: _1.id, name: _1.name, number: _1.number, icon: _1.icon, home_label: _1.home_title } }
    end
  end
end
