module Api
  module V1
    class EmergencyNumbersController < BaseController
      # GET /api/v1/emergency_numbers ->
      #   { data: { categories: [ { key:, name:, numbers: [ { id:, name:, number:, alternative_number:,
      #                                                       icon:, tags: [], show_on_home:, home_label: } ] } ],
      #             filters: [ { key:, name: } ] } }
      # The whole directory in one answer (a few dozen rows), the same for every caller. The apps keep
      # the last answer for offline use; a conditional GET answers 304 while nothing changed.
      def index
        numbers = EmergencyNumber.ordered.to_a
        expires_in 5.minutes, public: true
        # The section and filter names live in the locale file: a deploy that renames one changes the ETag.
        return unless stale?(etag: [ numbers.map(&:cache_key_with_version), I18n.t("emergency_numbers") ], public: true)

        render json: { data: EmergencyNumberSerializer.directory(numbers) }
      end
    end
  end
end
