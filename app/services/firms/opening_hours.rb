module Firms
  # Whether a firm is open at a moment (Cairo time) and the line the apps show under its name:
  #   open around the clock      -> "مفتوح ٢٤ ساعة"
  #   open                       -> "مفتوح · يقفل ١٢ بالليل"
  #   closed, opens later today  -> "مقفول · يفتح ٥ العصر"
  #   closed, opens tomorrow     -> "مقفول · يفتح بكرة ١٠ الصبح"
  #   closed, opens another day  -> "مقفول · يفتح السبت ١٠ الصبح"
  # A firm's note ("بالحجز المسبق") replaces the line when set. Without any hours, open is nil
  # (unknown) and so is the line, unless there is a note.
  #
  # Reads `firm.hours`: preload them on lists (`includes(:hours)`).
  class OpeningHours
    Status = Data.define(:open, :text)

    DAY_NAMES = %w[ السبت الحد الاتنين التلات الأربع الخميس الجمعة ].freeze

    def self.status(firm, at: Time.current) = new(firm, at).status

    def initialize(firm, at)
      @firm = firm
      @at = at.in_time_zone("Africa/Cairo")
      @day = FirmHour.day_index(@at)
      @minute = (@at.hour * 60) + @at.min
    end

    def status
      open, text = compute
      Status.new(open:, text: @firm.hours_note.presence || text)
    end

    # "١٢ بالليل", "١٠:٣٠ الصبح", "٥ العصر": a time of day as people say it in Egypt.
    def self.clock(minute)
      hour, min = (minute % 1440).divmod(60)
      period = case hour
      when 5..11 then "الصبح"
      when 12..14 then "الضهر"
      when 15..17 then "العصر"
      else "بالليل"
      end
      twelve = hour % 12
      twelve = 12 if twelve.zero?
      time = min.zero? ? ArabicText.digits(twelve) : "#{ArabicText.digits(twelve)}:#{ArabicText.digits(min.to_s.rjust(2, '0'))}"
      "#{time} #{period}"
    end

    private

    def compute
      return [ true, "مفتوح ٢٤ ساعة" ] if @firm.open_24h?

      ranges = @firm.hours.reject(&:closed?)
      return [ nil, nil ] if @firm.hours.empty?

      current = ranges.find { |r| r.day_of_week == @day && r.covers?(@minute) } ||
                ranges.find { |r| r.day_of_week == yesterday && r.spills_into?(@minute) }
      return [ true, current.all_day? ? "مفتوح" : "مفتوح · يقفل #{self.class.clock(current.closes_minute)}" ] if current

      [ false, closed_text(ranges) ]
    end

    def closed_text(ranges)
      (0..7).each do |offset|
        day = (@day + offset) % 7
        opening = ranges.select { |r| r.day_of_week == day && (offset.positive? || r.opens_minute > @minute) }
                        .min_by(&:opens_minute)
        next unless opening

        when_text = case offset
        when 0 then ""
        when 1 then "بكرة "
        else "#{DAY_NAMES[day]} "
        end
        return "مقفول · يفتح #{when_text}#{self.class.clock(opening.opens_minute)}"
      end
      "مقفول"
    end

    def yesterday = (@day + 6) % 7
  end
end
