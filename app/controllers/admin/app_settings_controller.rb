module Admin
  # The values the apps read from GET /api/v1/app_config: support accounts, contact links, the
  # minimum Android version. Admins see them; super admins change them (BaseController).
  class AppSettingsController < BaseController
    def show
      @values = AppSetting.to_h
      @errors = {}
    end

    def update
      submitted = params.fetch(:settings, {}).permit(*AppSetting::DEFINITIONS.keys).to_h
      invalid = AppSetting.update_all_from(submitted, AppSetting::GROUPS.keys)
      if invalid.empty?
        redirect_to admin_app_settings_path, notice: "تم حفظ الإعدادات. تصل للتطبيق خلال ٥ دقائق."
      else
        @values = AppSetting.to_h.merge(submitted)
        @errors = invalid.to_h { |setting| [ setting.key, setting.errors[:value].to_sentence ] }
        render :show, status: :unprocessable_content
      end
    end
  end
end
