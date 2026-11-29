module Api
  module V1
    # The signed-in user's profile picture. Both actions answer with the user, as GET /me does,
    # so the app can store the new avatar_url straight away.
    class AvatarsController < BaseController
      include ImageUploadParam

      before_action :authenticate_user!

      # PUT /api/v1/me/avatar  multipart "avatar" (PNG/JPEG/WEBP, up to 2MB)
      # Replaces any earlier picture, which Active Storage purges in the background.
      def update
        current_user.avatar.attach(image_upload(:avatar))
        current_user.save! # attach does not raise; this surfaces its validation errors as a 422
        render_record(current_user, UserSerializer)
      end

      # DELETE /api/v1/me/avatar  (also fine without a picture)
      def destroy
        current_user.avatar.purge_later
        render_record(current_user, UserSerializer)
      end
    end
  end
end
