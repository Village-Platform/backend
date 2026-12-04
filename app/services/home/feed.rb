module Home
  # Everything the app's home screen shows, for GET /api/v1/home. The sections are the same for
  # every caller, so they are built once and cached for CACHE_TTL; only `user` is per request.
  # Each section is one or two queries with its associations preloaded.
  module Feed
    CACHE_KEY = "home/feed/v1".freeze
    CACHE_TTL = 60.seconds
    NEWS_ITEMS = 2
    MARKET_ITEMS = 6
    FEATURED_FIRMS = 5
    EXCERPT_LENGTH = 140
    # The label the home cards show; "deaths" reads in the singular there.
    NAME_PREFIXES = %w[ أم ام أبو ابو عبد ].freeze
    TYPE_LABELS = { "news" => "خبر", "announcement" => "إعلان", "article" => "مقال", "deaths" => "وفاة" }.freeze

    module_function

    def call(user:)
      { user: user && user_section(user) }.merge(shared)
    end

    def shared
      Rails.cache.fetch(CACHE_KEY, expires_in: CACHE_TTL) do
        {
          categories: categories,
          latest_news: latest_news,
          new_in_market: new_in_market,
          featured_businesses: featured_businesses,
          emergency_numbers: emergency_numbers
        }.as_json
      end
    end

    def user_section(user)
      first_name = first_name(user.name)
      {
        id: user.id,
        first_name:,
        avatar_initial: first_name[0],
        avatar_url: (AttachmentSerializer.path(user.avatar) if user.avatar.attached?),
        unread_notifications_count: user.notifications.unread.count
      }
    end

    # The first word of the name, or the first two after أم / أبو / عبد ("أم أحمد", "عبد الله").
    def first_name(name)
      words = name.to_s.split
      words.size > 1 && NAME_PREFIXES.include?(words.first) ? words.first(2).join(" ") : words.first.to_s
    end

    def categories
      Category.active.ordered.with_attached_icon_image.map { CategorySerializer.render(_1) }
    end

    def latest_news
      top, *rest = Article.published.latest_first.includes(:author, attachments_attachments: :blob).limit(NEWS_ITEMS + 1).to_a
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
        title: article.title,
        kind: article.kind,
        type_label: TYPE_LABELS[article.kind],
        excerpt: article.body.to_s.squish.truncate(EXCERPT_LENGTH),
        cover_url: cover && AttachmentSerializer.path(cover),
        published_at: article.published_at
      }
    end

    def new_in_market
      Listing.visible.latest_first.includes(images: { file_attachment: :blob }).limit(MARKET_ITEMS).map do |listing|
        cover = listing.images.first
        {
          id: listing.id,
          title: listing.title,
          cover_thumb_url: cover && ListingSerializer.variant_path(cover, :thumb),
          price: listing.price,
          price_type: listing.price_type,
          price_text: listing.price_text,
          created_at: listing.created_at
        }
      end
    end

    # A random few of the featured firms, so each gets its turn; the pick holds for CACHE_TTL.
    def featured_businesses
      Firm.visible.featured.reorder(Arel.sql("RANDOM()")).limit(FEATURED_FIRMS)
          .includes(:hours, category: { icon_image_attachment: :blob }, attachments_attachments: :blob)
          .map { FirmSerializer.render(_1) }
    end

    def emergency_numbers
      EmergencyNumber.ordered.map { { id: _1.id, name: _1.name, number: _1.number } }
    end
  end
end
