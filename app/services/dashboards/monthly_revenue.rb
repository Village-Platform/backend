module Dashboards
  # Approved subscription revenue per calendar month (Cairo time), oldest first, with empty
  # months filled in as zero so the chart always has `months` columns. One GROUP BY; if the
  # subscriptions table ever outgrows that, cache the result or keep a monthly rollup.
  class MonthlyRevenue
    Month = Data.define(:date, :cents)

    def self.call(months: 7) = new(months).call

    # Last month's approved revenue up to this moment one month ago. The dashboard compares
    # the month so far with this, so on the 2nd it weighs two days against two days instead
    # of against all of last month.
    def self.last_month_to_date(now: Time.current)
      a_month_ago = now - 1.month
      Subscription.active.where(reviewed_at: a_month_ago.beginning_of_month..a_month_ago).sum(:amount_cents)
    end

    def initialize(months)
      @months = months
    end

    def call
      first = (Time.zone.today.beginning_of_month - (@months - 1).months)
      totals = Subscription.active
                           .where(reviewed_at: first.in_time_zone..)
                           .group(Arel.sql(month_sql))
                           .sum(:amount_cents)
                           .transform_keys { |month| month.to_date }

      Array.new(@months) { |i| first + i.months }.map { |date| Month.new(date, totals.fetch(date, 0)) }
    end

    private

    # tzinfo name comes from the app's own config, never from input.
    def month_sql
      "date_trunc('month', timezone('#{Time.zone.tzinfo.name}', subscriptions.reviewed_at))"
    end
  end
end
