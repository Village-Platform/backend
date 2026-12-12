module Api
  module V1
    class HomeController < BaseController
      def show
        render json: { data: Home::Feed.call(user: current_user) }
      end
    end
  end
end
