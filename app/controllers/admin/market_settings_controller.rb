module Admin
  # The marketplace's limits (MarketSettings): durations, per-user caps, the report threshold and
  # the blocked words. Admins see them; super admins change them. An empty field falls back to
  # config/marketplace.yml.
  class MarketSettingsController < BaseController
    GROUPS = AppSetting::MARKET_GROUPS.keys.freeze
    KEYS = AppSetting::DEFINITIONS.each_value.select { GROUPS.include?(_1.group) }.map(&:key).freeze

    def show
      @values = AppSetting.where(key: KEYS).pluck(:key, :value).to_h
      @errors = {}
    end

    def update
      submitted = params.fetch(:settings, {}).permit(*KEYS).to_h
      invalid = AppSetting.update_all_from(submitted, GROUPS)
      if invalid.empty?
        redirect_to admin_market_settings_path, notice: "تم حفظ إعدادات السوق. تُطبَّق خلال دقيقة."
      else
        @values = AppSetting.where(key: KEYS).pluck(:key, :value).to_h.merge(submitted)
        @errors = invalid.to_h { |setting| [ setting.key, setting.errors[:value].to_sentence ] }
        render :show, status: :unprocessable_content
      end
    end
  end
end
