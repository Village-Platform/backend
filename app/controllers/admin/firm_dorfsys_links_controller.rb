module Admin
  # Links a firm to the DorfSys restaurant it takes food orders through, or clears the link. Both
  # are writes, so super admins only (Admin::BaseController). The slug must be one DorfSys lists
  # now, so a typo can't link a firm to nothing.
  class FirmDorfsysLinksController < BaseController
    before_action :set_firm

    def update
      slug = params.require(:dorfsys_slug).to_s.strip
      directory = Dorfsys::Directory.load
      return redirect_to admin_firm_path(@firm), alert: "تعذر الوصول إلى DorfSys، جرّب تاني بعد شوية." if directory.error

      restaurant = directory.find(slug)
      return redirect_to admin_firm_path(@firm), alert: "المطعم ده مش موجود في قائمة DorfSys." unless restaurant

      taken = Firm.where(dorfsys_slug: slug).where.not(id: @firm.id).first
      return redirect_to admin_firm_path(@firm), alert: "المطعم ده مربوط بالفعل بنشاط «#{taken.name}». الغي الربط هناك الأول." if taken

      if @firm.update(dorfsys_slug: slug)
        redirect_to admin_firm_path(@firm), notice: "تم ربط النشاط بمطعم #{Dorfsys::Directory.label(restaurant)} على DorfSys."
      else
        redirect_to admin_firm_path(@firm), alert: @firm.errors.full_messages.to_sentence
      end
    end

    # Clearing always works, even on a firm whose other fields no longer pass validation.
    def destroy
      @firm.update_columns(dorfsys_slug: nil, updated_at: Time.current)
      redirect_to admin_firm_path(@firm), notice: "تم إلغاء ربط النشاط بـ DorfSys."
    end

    private

    def set_firm
      @firm = Firm.find(params[:firm_id])
    end
  end
end
