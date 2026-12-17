# == Schema Information
#
# Table name: firms
#
#  id               :bigint           not null, primary key
#  address          :string
#  deleted_at       :datetime
#  description      :text
#  dorfsys_slug     :string
#  facebook_url     :string
#  featured         :boolean          default(FALSE), not null
#  hours_note       :string
#  latitude         :decimal(10, 6)
#  longitude        :decimal(10, 6)
#  name             :string           not null
#  open_24h         :boolean          default(FALSE), not null
#  phone            :string
#  rejection_reason :text
#  reviewed_at      :datetime
#  status           :integer          default("pending"), not null
#  whatsapp         :string
#  working_hours    :string
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  category_id      :bigint           not null
#  owner_id         :bigint           not null
#  reviewed_by_id   :bigint
#
# Indexes
#
#  index_firms_on_address_trigram         (lower((address)::text) gin_trgm_ops) USING gin
#  index_firms_on_category_id_and_status  (category_id,status)
#  index_firms_on_dorfsys_slug            (dorfsys_slug) UNIQUE WHERE ((dorfsys_slug IS NOT NULL) AND (deleted_at IS NULL))
#  index_firms_on_featured                (featured) WHERE featured
#  index_firms_on_name_trigram            (lower((name)::text) gin_trgm_ops) USING gin
#  index_firms_on_owner_id                (owner_id)
#  index_firms_on_phone_trigram           (lower((phone)::text) gin_trgm_ops) USING gin
#  index_firms_on_search_name_trigram     (translate(lower((name)::text), 'أإآٱةىًٌٍَُِّْـ'::text, 'ااااهي'::text) gin_trgm_ops) USING gin
#  index_firms_on_status                  (status)
#
# Foreign Keys
#
#  fk_rails_...  (category_id => categories.id)
#  fk_rails_...  (owner_id => users.id)
#  fk_rails_...  (reviewed_by_id => users.id)
#
class Firm < ApplicationRecord
  # Public: what FirmSerializer shows. `owner` is admin-only — it leads to the owner's phone.
  ransack_tiers public: %w[ id name description phone whatsapp address working_hours status
                            category_id owner_id created_at ],
                admin: %w[ updated_at deleted_at ],
                public_associations: %w[ category ],
                admin_associations: %w[ owner ]

  # pending   -> submitted (or edited) by an owner who cannot publish directly, waiting for review
  # active    -> approved, or created by someone who can publish directly
  # suspended -> hidden by a super admin (moderation), or rejected in review (rejection_reason set)
  # Note: every active firm is public, whoever owns it.
  acts_as_paranoid
  include ImageAttachments

  enum :status, { pending: 0, active: 1, suspended: 2 }, default: :pending, validate: true

  belongs_to :category
  belongs_to :owner, class_name: "User", inverse_of: :firms, with_deleted: true
  belongs_to :reviewed_by, class_name: "User", optional: true, with_deleted: true
  # Structured opening hours (FirmHour); `working_hours` stays as the old free text, still served.
  has_many :hours, -> { order(:day_of_week, :opens_minute) }, class_name: "FirmHour", inverse_of: :firm,
                   dependent: :delete_all

  # Name search with Arabic spellings folded (ArabicText), matching index_firms_on_search_name_trigram.
  SEARCH_NAME = "translate(lower((firms.name)::text), " \
                "'#{ArabicText::FOLD_FROM}#{ArabicText::DROP}'::text, '#{ArabicText::FOLD_TO}'::text)".freeze
  scope :search, ->(term) { where("#{SEARCH_NAME} LIKE ?", "%#{sanitize_sql_like(ArabicText.fold(term))}%") }

  # Open at `at` (Cairo time): open around the clock, or a range today covers it, or last night's
  # range runs past midnight into it. Firms without hours are never "open now".
  scope :open_now, ->(at = Time.current) {
    at = at.in_time_zone("Africa/Cairo")
    day = FirmHour.day_index(at)
    hours = FirmHour.where(closed: false).where(<<~SQL.squish, day:, yesterday: (day + 6) % 7, minute: (at.hour * 60) + at.min)
      (day_of_week = :day AND (
        (opens_minute < closes_minute AND opens_minute <= :minute AND :minute < closes_minute)
        OR (closes_minute < opens_minute AND opens_minute <= :minute)
        OR opens_minute = closes_minute))
      OR (day_of_week = :yesterday AND closes_minute < opens_minute AND :minute < closes_minute)
    SQL
    where(open_24h: true).or(where(id: hours.select(:firm_id)))
  }
  scope :featured, -> { where(featured: true) }
  scope :within, ->(min_lat:, max_lat:, min_lng:, max_lng:) {
    where(latitude: min_lat..max_lat, longitude: min_lng..max_lng)
  }

  # Public listing: every approved firm. Keep reading through this scope rather than `active`, so the
  # rule stays in one place.
  scope :visible, -> { active }

  # The same rule as `visible`, for one loaded firm.
  def visible? = active? && !deleted?

  # One spelling per number (PhoneNumber): +2010…, 0020 10… and 010… are all stored as 010…, so
  # duplicates can be found and searches typed as 010… match. Rows saved before this are rewritten
  # by Firms::NormalizePhones (/admin/firm_phones, or `bin/rails firms:normalize_phones`).
  normalizes :phone, :whatsapp, with: ->(phone) { PhoneNumber.normalize(phone) }
  # The DorfSys restaurant this firm takes food orders through (Dorfsys::Availability). Set by super
  # admins from DorfSys's own list; blank means not linked.
  normalizes :dorfsys_slug, with: ->(slug) { slug.strip.presence }

  validates :name, presence: true, length: { maximum: 150 }
  validate :facebook_url_must_use_facebook_https_host, if: :facebook_url?
  validates :hours_note, length: { maximum: 100 }
  # Unique among live firms, like index_firms_on_dorfsys_slug: a deleted firm frees its restaurant.
  validates :dorfsys_slug, length: { maximum: 100 }, allow_nil: true,
                           uniqueness: { conditions: -> { where(deleted_at: nil) } }
  validates :latitude, numericality: { greater_than_or_equal_to: -90, less_than_or_equal_to: 90 }, allow_nil: true
  validates :longitude, numericality: { greater_than_or_equal_to: -180, less_than_or_equal_to: 180 }, allow_nil: true

  def rejected?
    suspended? && rejection_reason.present?
  end

  def facebook_url_must_use_facebook_https_host
    # Existing Facebook links may contain unescaped Arabic in their paths; escape non-ASCII
    # characters for parsing while still letting URI reject spaces and other malformed syntax.
    uri = URI.parse(URI::DEFAULT_PARSER.escape(facebook_url, /[^\x00-\x7F]/))
    host = uri.host&.downcase
    valid_host = host == "facebook.com" || host&.end_with?(".facebook.com")

    return if uri.scheme&.downcase == "https" && valid_host && uri.userinfo.nil?

    errors.add(:facebook_url, :invalid)
  rescue URI::InvalidURIError
    errors.add(:facebook_url, :invalid)
  end

  # The owner shown on the firm page, or nil. Staff accounts own the directory entries imported
  # by the team (e.g. from Google Maps); naming them as the owner would mislead, so they stay
  # hidden, and so does an owner whose account was deleted.
  def public_owner
    owner unless owner.nil? || owner.deleted? || owner.reviewer?
  end

  def self.ransackable_scopes(auth_object = nil)
    %w[ visible ]
  end
end
