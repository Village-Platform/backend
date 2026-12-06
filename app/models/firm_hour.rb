# One opening range of a firm on one day of the week. Days run Saturday first, as the week does
# in Egypt: 0 Saturday, 1 Sunday … 6 Friday. Times are minutes after midnight (0..1439).
#
# A range whose closing time is not after its opening time runs past midnight into the next day
# (15:00–00:00, 18:00–02:00); one that opens and closes at the same minute covers the whole day.
# A day may hold several ranges (a clinic open 9–1 and 5–10). `closed` marks a day off explicitly.
# == Schema Information
#
# Table name: firm_hours
#
#  id            :bigint           not null, primary key
#  closed        :boolean          default(FALSE), not null
#  closes_minute :integer
#  day_of_week   :integer          not null
#  opens_minute  :integer
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  firm_id       :bigint           not null
#
# Indexes
#
#  index_firm_hours_on_firm_id_and_day_of_week  (firm_id,day_of_week)
#
# Foreign Keys
#
#  fk_rails_...  (firm_id => firms.id) ON DELETE => cascade
#
# Check Constraints
#
#  firm_hours_day_of_week_range  (day_of_week >= 0 AND day_of_week <= 6)
#  firm_hours_minutes_range      (closed OR opens_minute >= 0 AND opens_minute <= 1439 AND closes_minute >= 0 AND closes_minute <= 1439)
#
class FirmHour < ApplicationRecord
  DAYS = 0..6
  DAY_NAMES = %w[ السبت الأحد الاثنين الثلاثاء الأربعاء الخميس الجمعة ].freeze

  belongs_to :firm, inverse_of: :hours

  validates :day_of_week, inclusion: { in: DAYS }
  validates :opens_minute, :closes_minute, presence: true, inclusion: { in: 0..1439 }, unless: :closed?

  # Saturday-first day index of a time (Ruby's wday is Sunday-first).
  def self.day_index(time) = (time.wday + 1) % 7

  def overnight? = !closed? && closes_minute < opens_minute
  def all_day? = !closed? && closes_minute == opens_minute

  # Open at `minute` of its own day (not counting the part that spills into the next day).
  def covers?(minute)
    return false if closed?
    return true if all_day?
    return minute >= opens_minute if overnight?

    minute >= opens_minute && minute < closes_minute
  end

  # Open at `minute` of the day after its own, through the part past midnight.
  def spills_into?(minute) = overnight? && minute < closes_minute

  def self.time_text(minute) = minute && format("%02d:%02d", *minute.divmod(60))

  def opens_at = self.class.time_text(opens_minute)
  def closes_at = self.class.time_text(closes_minute)
end
