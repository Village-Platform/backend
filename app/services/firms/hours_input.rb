module Firms
  # Structured opening hours from a firm create / edit request, in either shape:
  #
  #   hours:      [{ day_of_week: 0, opens_at: "10:00", closes_at: "23:00" },
  #                { day_of_week: 6, is_closed: true }, …]   (several ranges a day are fine)
  #   same_hours: { opens_at: "15:00", closes_at: "00:00", closed_days: [6] }   (every other day alike)
  #
  # plus `is_24h` and `hours_note`. Times are "HH:MM" (24h clock, Arabic digits accepted); a closing
  # time not after the opening one runs past midnight. Only the keys sent are applied: hours that are
  # not sent stay as they are. Sending hours replaces all of a firm's rows.
  class HoursInput
    KEYS = %w[ hours same_hours is_24h hours_note ].freeze
    TIME = /\A(\d{1,2}):(\d{2})\z/

    # Removes the hour keys from `attributes` (a permitted params hash) and returns them, or nil.
    def self.extract!(attributes)
      taken = attributes.to_h.slice(*KEYS)
      KEYS.each { |key| attributes.delete(key) }
      taken.empty? ? nil : new(taken)
    end

    def initialize(values)
      @values = values.with_indifferent_access
    end

    # Applies to `firm`; returns whether the hours themselves changed (for review).
    # Raises ActiveRecord::RecordInvalid (with Arabic messages on :hours) on a bad time.
    def apply(firm)
      firm.open_24h = ActiveModel::Type::Boolean.new.cast(@values[:is_24h]) if @values.key?(:is_24h)
      firm.hours_note = @values[:hours_note].to_s.strip.presence if @values.key?(:hours_note)
      rows = parsed_rows(firm)
      return false if rows.nil?

      firm.hours.delete_all if firm.persisted?
      firm.hours.reset
      rows.each { |row| firm.hours.build(row) }
      true
    end

    private

    def parsed_rows(firm)
      if @values[:same_hours].present?
        same = @values[:same_hours]
        closed_days = Array(same[:closed_days]).map(&:to_i)
        opens = minute(same[:opens_at], firm)
        closes = minute(same[:closes_at], firm)
        FirmHour::DAYS.map do |day|
          closed_days.include?(day) ? { day_of_week: day, closed: true } : { day_of_week: day, opens_minute: opens, closes_minute: closes }
        end
      elsif @values.key?(:hours)
        Array(@values[:hours]).map do |row|
          day = row[:day_of_week].to_i
          invalid!(firm) unless FirmHour::DAYS.cover?(day) && row[:day_of_week].to_s.match?(/\A\d\z/)
          if ActiveModel::Type::Boolean.new.cast(row[:is_closed])
            { day_of_week: day, closed: true }
          else
            { day_of_week: day, opens_minute: minute(row[:opens_at], firm), closes_minute: minute(row[:closes_at], firm) }
          end
        end
      end
    end

    # "15:00" -> 900; "24:00" means midnight -> 0.
    def minute(text, firm)
      match = TIME.match(ArabicText.latin_digits(text.to_s.strip))
      invalid!(firm) unless match
      hour, min = match[1].to_i, match[2].to_i
      invalid!(firm) unless (hour <= 23 || (hour == 24 && min.zero?)) && min <= 59
      ((hour % 24) * 60) + min
    end

    def invalid!(firm)
      firm.errors.add(:hours, I18n.t("errors.api.invalid_hours"))
      raise ActiveRecord::RecordInvalid, firm
    end
  end
end
