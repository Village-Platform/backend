module Notifications
  # Where a tap on a notification leads: a screen from a closed list plus a record id. The apps map
  # "screen" to a route and open the inbox for any screen they do not know, which is what keeps old
  # app versions safe when a screen is added here (add it, then ship an app that handles it).
  class Destination
    SCREENS = %w[ none article firm category my_listing food_order my_wanted_request saved_search ].freeze
    # my_listing, my_wanted_request and saved_search open the recipient's own record, and food_order
    # a DorfSys order by its tracking token: system notifications only.
    ADMIN_SCREENS = (SCREENS - %w[ my_listing food_order my_wanted_request saved_search ]).freeze

    attr_reader :screen, :id

    def self.none = new(screen: "none")

    def initialize(screen:, id: nil)
      @screen = screen.to_s
      @id = id.presence
    end

    def valid? = error.nil?

    # Arabic, for the admin forms.
    def error
      return "الشاشة غير معروفة." unless SCREENS.include?(screen)
      return if screen == "none"
      return "يجب تحديد رقم العنصر." if id.nil?

      "العنصر المطلوب غير موجود أو غير منشور." if target.nil?
    end

    # The record a tap opens, if it can still be shown: approved articles that are published or
    # scheduled (a campaign is sent when its article goes live), visible firms.
    def target
      return @target if defined?(@target)

      @target = case screen
      when "article" then Article.approved.where.not(published_at: nil).find_by(id:)
      when "firm" then Firm.visible.find_by(id:)
      when "category" then Category.find_by(id:)
      when "my_listing" then Listing.find_by(id:)
      when "my_wanted_request" then WantedRequest.find_by(id:)
      when "saved_search" then SavedSearch.find_by(id:)
      when "food_order" then id # the order lives in DorfSys; the app reads it from there
      end
    end

    # Can a tap open it right now? A scheduled article is a valid destination to save, but not yet
    # to send.
    def live?
      valid? && (screen != "article" || target.published?)
    end

    # Where a tap leads on a dashboard browser (web push). The service worker opens it on its own
    # origin, so this is a path, and the screen → page mapping lives here beside the routes.
    def admin_path
      routes = Rails.application.routes.url_helpers
      case screen
      when "article" then routes.admin_article_path(id)
      when "firm" then routes.admin_firm_path(id)
      when "category" then routes.admin_category_path(id)
      when "my_listing" then routes.admin_listing_path(id)
      when "my_wanted_request" then routes.admin_wanted_request_path(id)
      else routes.admin_root_path
      end
    end

    # FCM data values must be strings.
    def to_data
      screen == "none" ? { "screen" => "none" } : { "screen" => screen, "id" => id.to_s }
    end
  end
end
