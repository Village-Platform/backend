module Api
  module V1
    class HomeController < BaseController
      def show
        render json: { data: Home::Feed.call(user: current_user, real_estate: real_estate_enabled?) }
      end
    end
  end
end
