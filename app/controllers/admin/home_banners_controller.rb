module Admin
  class HomeBannersController < BaseController
    before_action :set_home_banner, only: %i[edit update destroy]

    def index
      @home_banners, @meta = paginate(HomeBanner.with_attached_image.with_attached_video.ordered)
    end

    def new
      @home_banner = HomeBanner.new(position: (HomeBanner.maximum(:position) || 0) + 1)
    end

    def create
      @home_banner = HomeBanner.new(home_banner_params)
      if @home_banner.save
        redirect_to admin_home_banners_path, notice: "تم إضافة الإعلان."
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit; end

    def update
      @home_banner.assign_attributes(home_banner_params)
      @home_banner.video = nil if params.dig(:home_banner, :remove_video) == "1" # detached and purged on save
      if @home_banner.save
        redirect_to admin_home_banners_path, notice: "تم حفظ تعديلات الإعلان."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      destroy_and_redirect(@home_banner, admin_home_banners_path)
    end

    def bulk_destroy
      bulk_destroy_in(HomeBanner.all, fallback: admin_home_banners_path)
    end

    private

    def set_home_banner
      @home_banner = HomeBanner.with_attached_image.with_attached_video.find(params[:id])
    end

    def home_banner_params
      params.require(:home_banner).permit(:title, :description, :destination, :active, :position, :image, :video)
    end
  end
end
