# One value the apps read from GET /api/v1/app_config, edited by super admins on the dashboard's
# "إعدادات التطبيق" page. Only the keys in DEFINITIONS exist; a key with no row (or a blank value) is
# unset, and the apps hide whatever it would have shown.
class AppSetting < ApplicationRecord
  Definition = Data.define(:key, :type, :group, :label, :hint)

  PHONE = /\A01[0125]\d{8}\z/

  # Shown on the apps' support screen while support_message is unset.
  DEFAULT_SUPPORT_MESSAGE = "شكرًا إنك فكّرت تدعمنا ❤️ الدعم اختياري خالص، والتطبيق هيفضل مجاني للكل. " \
                            "أي مبلغ مهما كان بيساعدنا نكمّل ونطوّر خدمات أجهور.".freeze

  DEFINITIONS = [
    Definition.new("support_instapay", :string, :support, "عنوان إنستاباي",
                   "اسم المستخدم (مثل name@instapay) أو رقم الموبايل المربوط بإنستاباي."),
    Definition.new("support_instapay_link", :url, :support, "رابط الدفع على إنستاباي",
                   "اختياري. رابط ipn.eg يفتح تطبيق إنستاباي مباشرة."),
    Definition.new("support_vodafone_cash", :phone, :support, "رقم فودافون كاش", "١١ رقم يبدأ بـ 010."),
    Definition.new("support_message", :text, :support, "رسالة الشكر",
                   "تظهر في شاشة الدعم. اتركها فارغة لاستخدام الرسالة الافتراضية."),
    Definition.new("contact_facebook_url", :url, :contact, "صفحة فيسبوك", "رابط https://facebook.com/..."),
    Definition.new("contact_whatsapp", :phone, :contact, "رقم واتساب", "١١ رقم، يفتح محادثة واتساب مع هذا الرقم."),
    Definition.new("android_min_version_code", :integer, :android, "أقل إصدار مسموح (versionCode)",
                   "النسخ الأقدم من هذا الرقم تُجبر على التحديث من جوجل بلاي. اتركه فارغاً لإيقاف الإجبار.")
  ].index_by(&:key).freeze

  GROUPS = { support: "الدعم", contact: "تواصل معنا", android: "تطبيق أندرويد" }.freeze

  attr_readonly :key

  validates :key, presence: true, uniqueness: true, inclusion: { in: DEFINITIONS.keys }
  validates :value, length: { maximum: 1000 }
  validate :value_matches_type

  normalizes :value, with: ->(value) { value.to_s.strip.presence }
  # Phones are stored in one local spelling (PhoneNumber: "+20 10…" -> "010…"), so the apps can
  # build tel: and wa.me links from them as they are.
  before_validation { self.value = PhoneNumber.normalize(value) if value && DEFINITIONS[key]&.type == :phone }

  def definition = DEFINITIONS.fetch(key)

  # { "support_instapay" => "name@instapay", ... } for every key, nil when unset.
  def self.to_h
    DEFINITIONS.keys.index_with(nil).merge(where(key: DEFINITIONS.keys).pluck(:key, :value).to_h)
  end

  # The app_config payload: support, contact and android sections, unset values as null (the
  # support message falls back to DEFAULT_SUPPORT_MESSAGE).
  def self.app_config
    values = to_h
    {
      support: {
        instapay: values["support_instapay"],
        instapay_link: values["support_instapay_link"],
        vodafone_cash: values["support_vodafone_cash"],
        message: values["support_message"] || DEFAULT_SUPPORT_MESSAGE
      },
      contact: {
        facebook_url: values["contact_facebook_url"],
        whatsapp: values["contact_whatsapp"]
      },
      android: {
        min_version_code: values["android_min_version_code"]&.to_i
      }
    }
  end

  # Saves the submitted values ({ key => value }) in one transaction; a blank value deletes the row.
  # Returns the records that failed validation (empty when everything saved).
  def self.update_all_from(params)
    invalid = []
    transaction do
      DEFINITIONS.each_key do |key|
        next unless params.key?(key)

        value = params[key].to_s.strip
        setting = find_or_initialize_by(key:)
        if value.empty?
          setting.destroy! if setting.persisted?
        else
          setting.value = value
          invalid << setting unless setting.save
        end
      end
      raise ActiveRecord::Rollback if invalid.any?
    end
    invalid
  end

  private

  def value_matches_type
    return if value.nil? || !DEFINITIONS.key?(key)

    case definition.type
    when :phone
      errors.add(:value, "رقم موبايل مصري من ١١ رقم") unless value.match?(PHONE)
    when :url
      uri = URI.parse(value) rescue nil
      errors.add(:value, "رابط يبدأ بـ https://") unless uri.is_a?(URI::HTTPS) && uri.host.present?
    when :integer
      errors.add(:value, "رقم صحيح موجب") unless value.match?(/\A\d{1,9}\z/)
    end
  end
end
