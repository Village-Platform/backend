module Dashboards
  # A feed derived at read time from the newest rows of each source. It is not an event log:
  # it cannot say who did something. If audit becomes a requirement, write an events row from
  # Firms::Review / Articles::Review instead and read that.
  class RecentActivity
    Entry = Data.define(:icon, :text, :at, :path)

    def self.call(limit: 8) = new(limit).call

    def initialize(limit)
      @limit = limit
    end

    def call
      (firm_entries + article_entries)
        .sort_by(&:at).reverse.first(@limit)
    end

    private

    def routes = Rails.application.routes.url_helpers

    def firm_entries
      Firm.includes(:category).order(created_at: :desc).limit(@limit).map do |f|
        verb = f.pending? ? "طلب نشاط جديد" : "نشاط جديد"
        Entry.new(:firms, "#{verb}: #{f.name}", f.created_at, routes.admin_firm_path(f))
      end
    end

    def article_entries
      Article.published.order(published_at: :desc).limit(@limit).map do |a|
        Entry.new(:articles, "نشر مقال: #{a.display_title}", a.published_at, routes.admin_article_path(a))
      end
    end
  end
end
