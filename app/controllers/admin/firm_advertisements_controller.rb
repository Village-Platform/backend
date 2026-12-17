module Admin
  class FirmAdvertisementsController < BaseController
    before_action :load_firms, only: %i[new create edit update]
    before_action :set_firm_advertisement, only: %i[edit update destroy]

    def index
      @firm_advertisements, @meta = paginate(FirmAdvertisement.includes(firm: :category).ordered)
      @visible_firm_ids = Firm.visible.where(id: @firm_advertisements.map(&:firm_id)).pluck(:id).to_set
    end

    def new
      @firm_advertisement = FirmAdvertisement.new(position: (FirmAdvertisement.maximum(:position) || 0) + 1)
    end

    def create
      @firm_advertisement = FirmAdvertisement.new(firm_advertisement_params)
      if @firm_advertisement.save
        redirect_to admin_firm_advertisements_path, notice: "اتضاف إعلان المحل."
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit; end

    def update
      if @firm_advertisement.update(firm_advertisement_params)
        redirect_to admin_firm_advertisements_path, notice: "اتحفظت تعديلات إعلان المحل."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      destroy_and_redirect(@firm_advertisement, admin_firm_advertisements_path)
    end

    def bulk_destroy
      bulk_destroy_in(FirmAdvertisement.all, fallback: admin_firm_advertisements_path)
    end

    private

    def load_firms
      @firms = Firm.with_deleted.includes(:category).order(:name, :id)
      @visible_firm_ids = Firm.visible.where(id: @firms.map(&:id)).pluck(:id).to_set
    end

    def set_firm_advertisement
      @firm_advertisement = FirmAdvertisement.includes(firm: :category).find(params[:id])
    end

    def firm_advertisement_params
      params.require(:firm_advertisement).permit(:firm_id, :active, :position)
    end
  end
end
