module Api
  module V1
    # Images of a firm, one per request (at most ImageAttachments::MAX). Whoever may edit the
    # firm may change them. Both actions answer with the whole firm: a new image can send it back
    # to review (Firms::Update), and the app needs the new list.
    class FirmAttachmentsController < BaseController
      include ImageUploadParam

      before_action :authenticate_user!
      before_action :set_firm

      # POST /api/v1/firms/:firm_id/attachments  multipart "file" (PNG/JPEG/WEBP, up to 4MB)
      def create
        authorize @firm, :update?
        Firms::Update.call(firm: @firm, editor: current_user, image: image_upload(:file))
        render_record(@firm, FirmSerializer, status: :created, user: current_user)
      end

      # DELETE /api/v1/firms/:firm_id/attachments/:id
      def destroy
        authorize @firm, :update?
        @firm.attachments.find(params[:id]).purge_later
        render_record(@firm.reload, FirmSerializer, user: current_user)
      end

      private

      def set_firm
        @firm = policy_scope(Firm).find(params[:firm_id])
      end
    end
  end
end
