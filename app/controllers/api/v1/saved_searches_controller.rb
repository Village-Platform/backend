module Api
  module V1
    # The signed-in user's saved searches (نبهني), at /me/saved_searches.
    class SavedSearchesController < BaseController
      before_action :authenticate_user!
      before_action :set_search, except: %i[index create]

      def index
        records, meta = paginate(current_user.saved_searches.includes(:category).order(created_at: :desc, id: :desc))
        render_collection(records, meta, SavedSearchSerializer)
      end

      # From the market's current filters: saved_search[category_id], [label] (optional: the
      # sub-type and deal by default) and [filters] (the GET /listings params). At most
      # MarketSettings.max_saved_searches (403 saved_search_limit).
      def create
        search = current_user.with_lock do
          if current_user.saved_searches.count >= MarketSettings.max_saved_searches
            raise Submissions::LimitError.new("saved_search_limit", count: ArabicText.digits(MarketSettings.max_saved_searches))
          end

          current_user.saved_searches.build(search_params).tap do |search|
            search.filters_input = filters_param
            search.save!
          end
        end
        render_record(search, SavedSearchSerializer, status: :created)
      end

      # Rename, switch on or off (is_enabled), or replace the filters.
      def update
        @search.assign_attributes(params.require(:saved_search).permit(:label, :is_enabled))
        @search.filters_input = filters_param if params[:saved_search].key?(:filters)
        @search.save!
        render_record(@search, SavedSearchSerializer)
      end

      def destroy
        @search.destroy!
        head :no_content
      end

      # POST /me/saved_searches/:id/open: the user looked at its results; new_matches_count restarts.
      def open
        @search.update!(last_opened_at: Time.current)
        render_record(@search, SavedSearchSerializer)
      end

      private

      def set_search
        @search = current_user.saved_searches.find(params[:id])
      end

      def search_params
        params.require(:saved_search).permit(:category_id, :label, :is_enabled)
      end

      # Listings::Filter.normalize keeps only the market's filter keys and checks every value.
      def filters_param
        value = params.dig(:saved_search, :filters)
        value.respond_to?(:to_unsafe_h) ? value.to_unsafe_h : {}
      end
    end
  end
end
