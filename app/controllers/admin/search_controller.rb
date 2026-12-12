module Admin
  class SearchController < BaseController
    def index
      results = GlobalSearch.call(query: params[:q], scope: params[:scope].presence || "all")
      render json: results.map { |result| serialize(result) }
    end

    private

    def serialize(result)
      { type: result.type, title: result.title, subtitle: result.subtitle, url: record_path(result.record) }
    end

    # Super admins land on the edit form where one exists; admins cannot edit, so they get the page.
    def record_path(record)
      case record
      when Firm, User, Subscription then polymorphic_path([ :admin, record ])
      when Article, Category, SubscriptionPlan
        current_admin.super_admin? ? edit_polymorphic_path([ :admin, record ]) : polymorphic_path([ :admin, record ])
      end
    end
  end
end
