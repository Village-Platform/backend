# The emergency directory (GET /api/v1/emergency_numbers) and the Home shortcuts among it, managed
# from /admin/emergency_numbers. Section, filter tags and icon are fixed keys the apps know: the
# Arabic names come from config/locales/ar.yml (emergency_numbers.*); an icon an older app does not
# know shows as a plain phone.
# == Schema Information
#
# Table name: emergency_numbers
#
#  id                 :bigint           not null, primary key
#  alternative_number :string
#  category           :string           default("other"), not null
#  home_label         :string
#  icon               :string           default("phone"), not null
#  name               :string           not null
#  number             :string           not null
#  position           :integer          default(0), not null
#  show_on_home       :boolean          default(FALSE), not null
#  tags               :string           default([]), not null, is an Array
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#
# Indexes
#
#  index_emergency_numbers_on_number  (number) UNIQUE
#
class EmergencyNumber < ApplicationRecord
  # Sections of the directory, in display order.
  CATEGORIES = %w[ critical local_services utilities other ].freeze
  # Filter chips; a number may carry several.
  TAGS = %w[ immediate local_services utilities roads health ].freeze
  # Keys of the icons the Android app draws (EmergencyContactIcon); "phone" is the fallback.
  ICONS = %w[ phone ambulance police fire hospital station electricity government water gas sewage traffic
              highway child health support complaints telecom ].freeze

  DIGITS = ->(value) { ArabicText.latin_digits(value.to_s).gsub(/[^\d+]/, "") }

  scope :ordered, -> { order(:position, :id) }
  scope :on_home, -> { where(show_on_home: true) }

  normalizes :number, with: DIGITS
  normalizes :alternative_number, with: ->(value) { DIGITS.call(value).presence }
  normalizes :home_label, with: ->(value) { value.to_s.strip.presence }
  # Dashboard checkboxes send a blank hidden value; keep known keys once, in TAGS order.
  normalizes :tags, with: ->(value) { TAGS & Array(value).map(&:to_s) }

  validates :name, presence: true, length: { maximum: 40 }
  validates :number, presence: true, uniqueness: true, length: { maximum: 20 }
  validates :alternative_number, length: { maximum: 20 }
  validates :home_label, length: { maximum: 16 }
  validates :position, numericality: { only_integer: true }
  validates :category, inclusion: { in: CATEGORIES }
  validates :icon, inclusion: { in: ICONS }

  def self.category_name(key) = I18n.t(key, scope: "emergency_numbers.categories")
  def self.tag_name(key) = I18n.t(key, scope: "emergency_numbers.tags")
  def self.icon_name(key) = I18n.t(key, scope: "emergency_numbers.icons")

  # What a Home shortcut shows: the short label, or the name.
  def home_title = home_label || name
end
