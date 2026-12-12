module Api
  module V1
    # Public profiles. Their firms and articles come from GET /firms?f[owner_id_eq]= and
    # /articles?f[author_id_eq]=, which only ever list visible ones.
    class UsersController < BaseController
      before_action :set_user, only: :show

      # GET /api/v1/users/:id
      #
      # Name, picture, join date and how many live firms and published articles the user has
      # (PublicUserSerializer: never the phone, email or role).
      def show
        render_record(@user, PublicUserSerializer)
      end

      private

      # A user without public content, a deleted user and a missing id all answer the same 404
      # (UserPolicy#show?), so the response does not tell whether an account exists.
      def set_user
        @user = User.not_deleted.find(params[:id])
        raise ActiveRecord::RecordNotFound unless policy(@user).show?
      end
    end
  end
end
