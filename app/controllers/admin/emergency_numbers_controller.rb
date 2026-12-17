module Admin
  class EmergencyNumbersController < BaseController
    before_action :set_number, only: %i[edit update destroy]

    def index
      @numbers = EmergencyNumber.ordered
    end

    def new
      @number = EmergencyNumber.new(position: (EmergencyNumber.maximum(:position) || 0) + 1)
    end

    def create
      @number = EmergencyNumber.new(number_params)
      if @number.save
        redirect_to admin_emergency_numbers_path, notice: "تم إضافة الرقم."
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit; end

    def update
      if @number.update(number_params)
        redirect_to admin_emergency_numbers_path, notice: "تم حفظ التعديلات."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      destroy_and_redirect(@number, admin_emergency_numbers_path)
    end

    def bulk_destroy
      bulk_destroy_in(EmergencyNumber.all, fallback: admin_emergency_numbers_path)
    end

    private

    def set_number
      @number = EmergencyNumber.find(params[:id])
    end

    def number_params
      params.require(:emergency_number).permit(:name, :number, :alternative_number, :position, :category, :icon,
                                               :show_on_home, :home_label, tags: [])
    end
  end
end
