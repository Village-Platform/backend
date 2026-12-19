# One value edited by super admins on the dashboard. Only the keys in DEFINITIONS exist; a key with
# no row (or a blank value) is unset.
#
# - The app groups (support, contact, android) are what the apps read from GET /api/v1/app_config,
#   on the "إعدادات التطبيق" page; unset, the apps hide whatever it would have shown.
# - The market group is the marketplace's limits, on the "إعدادات السوق" page (MarketSettings);
#   unset, config/marketplace.yml's value applies.
class AppSetting < ApplicationRecord
  # `range` bounds an integer; `lines` is a list, one item per line.
  Definition = Data.define(:key, :type, :group, :label, :hint, :range) do
    def initialize(key:, type:, group:, label:, hint:, range: nil) = super
  end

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
                   "النسخ الأقدم من هذا الرقم تُجبر على التحديث من جوجل بلاي. اتركه فارغاً لإيقاف الإجبار."),

    Definition.new("market_listing_days", :integer, :market_listings, "مدة الإعلان (أيام)",
                   "كم يوماً يبقى الإعلان في السوق بعد نشره أو تجديده.", 1..365),
    Definition.new("market_max_open_listings", :integer, :market_listings, "أقصى عدد إعلانات مفتوحة للمستخدم",
                   "الإعلانات بانتظار المراجعة والمنشورة معاً.", 1..100),
    Definition.new("market_max_listings_per_day", :integer, :market_listings, "أقصى عدد إعلانات جديدة في اليوم",
                   "خلال ٢٤ ساعة، والمحذوفة تُحسب.", 1..100),
    Definition.new("market_reports_to_review", :integer, :market_listings, "عدد البلاغات لإعادة المراجعة",
                   "بعد هذا العدد من البلاغات منذ آخر نشر يخرج الإعلان من السوق وينتظر المراجعة.", 1..100),
    Definition.new("market_blocked_words", :lines, :market_listings, "كلمات ممنوعة",
                   "كلمة في كل سطر. الإعلان الذي يحتويها في العنوان أو الوصف ينتظر المراجعة ولا يُرفض تلقائياً."),
    Definition.new("market_real_estate_listing_days", :integer, :market_real_estate, "مدة إعلان العقارات (أيام)",
                   "كم يوماً يبقى إعلان العقار في السوق بعد نشره أو تجديده.", 1..365),
    Definition.new("market_real_estate_max_images", :integer, :market_real_estate, "أقصى عدد صور لإعلان العقار",
                   "باقي الأقسام ٥ صور.", 1..20),
    Definition.new("market_wanted_request_days", :integer, :market_wanted, "مدة طلب الشراء أو الإيجار (أيام)",
                   "كم يوماً يبقى الطلب ظاهراً بعد نشره.", 1..365),
    Definition.new("market_max_open_wanted_requests", :integer, :market_wanted, "أقصى عدد طلبات مفتوحة للمستخدم",
                   "الطلبات بانتظار المراجعة والمنشورة معاً.", 1..50),
    Definition.new("market_max_saved_searches", :integer, :market_saved_searches, "أقصى عدد تنبيهات «نبهني» للمستخدم",
                   nil, 1..50),
    Definition.new("market_saved_search_push_gap_minutes", :integer, :market_saved_searches, "أقل وقت بين إشعارين لنفس التنبيه (دقائق)",
                   "الإعلانات المطابقة خلال هذا الوقت تُجمع في إشعار واحد.", 1..10_080)
  ].index_by(&:key).freeze

  # The "إعدادات التطبيق" page.
  GROUPS = { support: "الدعم", contact: "تواصل معنا", android: "تطبيق أندرويد" }.freeze
  # The "إعدادات السوق" page (MarketSettings).
  MARKET_GROUPS = { market_listings: "إعلانات السوق", market_real_estate: "عقارات وأراضي",
                    market_wanted: "طلبات الشراء والإيجار", market_saved_searches: "نبهني" }.freeze
  MAX_LENGTH = { lines: 5000 }.freeze

  attr_readonly :key

  validates :key, presence: true, uniqueness: true, inclusion: { in: DEFINITIONS.keys }
  validate :value_length
  validate :value_matches_type

  normalizes :value, with: ->(value) { value.to_s.strip.presence }
  before_validation { self.value = value.lines.map(&:squish).compact_blank.uniq.join("\n").presence if value && DEFINITIONS[key]&.type == :lines }
  after_commit { MarketSettings.reload! if key.start_with?("market_") }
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
  # Only the keys of the groups named are read (the app groups by default). Returns the records that failed validation (empty when
  # everything saved).
  def self.update_all_from(params, groups = GROUPS.keys)
    invalid = []
    transaction do
      DEFINITIONS.each_value.select { groups.include?(_1.group) }.map(&:key).each do |key|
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
      range = definition.range
      if !value.match?(/\A\d{1,9}\z/)
        errors.add(:value, "رقم صحيح موجب")
      elsif range && !range.cover?(value.to_i)
        errors.add(:value, "رقم من #{ArabicText.digits(range.min)} إلى #{ArabicText.digits(range.max)}")
      end
    end
  end

  def value_length
    maximum = MAX_LENGTH.fetch(DEFINITIONS[key]&.type, 1000)
    errors.add(:value, :too_long, count: maximum) if value.to_s.length > maximum
  end
end
