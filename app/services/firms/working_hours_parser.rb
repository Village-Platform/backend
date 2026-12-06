module Firms
  # Best-effort reading of the old free-text working hours into FirmHour rows, for the one-off
  # migration (bin/rails firms:parse_working_hours). Returns nil when unsure: a person fixes those.
  #
  # Understands, with Arabic or Latin digits:
  #   "٢٤ ساعة", "طول اليوم"                       -> open around the clock
  #   "من ٣ إلى ١٢", "٩ص - ١١م", "10:30 - 22:00"   -> one range, every day
  #   "١٠ صباحاً إلى ١٠ مساءً"                       -> the same, with the time of day spelled out
  #   "من ٩ إلى ١ ومن ٥ إلى ١٠"                      -> two ranges a day
  #   "… ما عدا الجمعة", "… الجمعة إجازة"            -> those days closed
  # Without a time-of-day word, an opening hour of 1–6 is afternoon and 7–11 morning, and a closing
  # hour is read as the first one at least three hours after opening ("من ٣ إلى ١٢" is 15:00–00:00).
  class WorkingHoursParser
    Result = Data.define(:open_24h, :rows)

    DAYS = {
      "السبت" => 0, "الاحد" => 1, "الحد" => 1, "الاثنين" => 2, "الاتنين" => 2, "الثلاثاء" => 3, "التلات" => 3,
      "الثلاث" => 3, "الاربعاء" => 4, "الاربع" => 4, "الخميس" => 5, "الجمعه" => 6
    }.freeze
    # Grouped, so it stays one unit when spliced into a bigger pattern.
    DAY = /(?:#{Regexp.union(DAYS.keys.sort_by { -_1.length }).source})/
    OFF = /(?:اجازه|عطله|مغلق|مقفول|قافل)/
    EXCEPT = /(?:ما\s*عدا|عدا|الا)/
    MORNING = /(?:صباحا|صباحاً|صباح|الصبح|صبحا|ص)/
    NOON = /(?:ظهرا|ظهراً|الظهر|الضهر|ضهرا)/
    AFTERNOON = /(?:عصرا|عصراً|العصر)/
    EVENING = /(?:مساء|مساءً|مساءا|م)/
    # "٢ بالليل" is two after midnight, unlike "٢ م".
    NIGHT = /(?:بالليل|ليلا|ليلاً|الليل)/
    PERIOD = /(?:#{MORNING.source}|#{NOON.source}|#{AFTERNOON.source}|#{NIGHT.source}|#{EVENING.source})/
    TIME = /(\d{1,2})(?:[:.](\d{2}))?\s*(#{PERIOD.source})?(?![\p{Arabic}\d])/
    SEPARATOR = /\s*(?:-|–|—|الي|الى|إلى|إلي|ل|لـ|لحد|حتي|حتى|to)\s*/
    RANGE = /#{TIME.source}#{SEPARATOR.source}#{TIME.source}/
    ALL_DAY = /(?:24\s*ساع|طول\s*اليوم|علي\s*مدار\s*اليوم|علي\s*مدار\s*الساع)/
    # Words that may surround the hours without changing them.
    FILLER = /(?:من|يوميا|يوميًا|كل\s*يوم|طول\s*الاسبوع|و|،|,|\.|\s|ساعه|الساعه)+/

    def self.parse(text) = new(text).parse

    def initialize(text)
      @text = normalize(text)
    end

    def parse
      return nil if @text.blank?
      return Result.new(open_24h: true, rows: []) if @text.match?(ALL_DAY)

      closed_days = []
      rest = @text.gsub(/#{EXCEPT.source}\s*((?:#{DAY.source}(?:\s*(?:و|،|,)\s*)?)+)/) { closed_days.concat(days_in(Regexp.last_match(1))); " " }
      rest = rest.gsub(/(#{DAY.source})\s*#{OFF.source}/) { closed_days.concat(days_in(Regexp.last_match(1))); " " }
      # Any other day name means hours that differ by day: too varied to guess.
      return nil if rest.match?(DAY)

      ranges = []
      rest = rest.gsub(RANGE) { ranges << range(Regexp.last_match); " " }
      return nil if ranges.empty? || ranges.include?(nil)
      # Something else was written that we did not understand.
      return nil unless rest.gsub(FILLER, "").empty?

      rows = FirmHour::DAYS.flat_map do |day|
        if closed_days.include?(day)
          [ { day_of_week: day, closed: true } ]
        else
          ranges.map { |opens, closes| { day_of_week: day, opens_minute: opens, closes_minute: closes } }
        end
      end
      Result.new(open_24h: false, rows:)
    end

    private

    def normalize(text)
      ArabicText.fold(ArabicText.latin_digits(text)).gsub("ـ", "").gsub(/\s+/, " ").strip
    end

    def days_in(text) = text.scan(DAY).map { DAYS.fetch(_1) }

    # [opens_minute, closes_minute] from a RANGE match, or nil when the hours make no sense.
    def range(match)
      open_hour, open_min, open_period = match[1].to_i, match[2].to_i, match[3]
      close_hour, close_min, close_period = match[4].to_i, match[5].to_i, match[6]
      return nil unless [ open_hour, close_hour ].all? { _1.between?(0, 24) } && [ open_min, close_min ].all? { _1 < 60 }

      opens = (to_24(open_hour, open_period, opening: true) * 60) + open_min
      closes = if close_period
        (to_24(close_hour, close_period, opening: false) * 60) + close_min
      else
        guess_close(opens, close_hour, close_min)
      end
      [ opens % 1440, closes % 1440 ]
    end

    def to_24(hour, period, opening:)
      return hour % 24 if hour > 12
      case period
      when nil then opening ? guess_open(hour) : hour
      when /\A#{MORNING.source}\z/ then hour == 12 ? 0 : hour
      when /\A#{NOON.source}\z/ then hour == 12 || hour > 4 ? hour : hour + 12
      when /\A#{AFTERNOON.source}\z/ then hour == 12 ? 12 : hour + 12
      when /\A#{NIGHT.source}\z/ then hour == 12 ? 0 : (hour <= 5 ? hour : hour + 12)
      else
        # "١٢ مساءً" / "١٢ بالليل" closing is midnight; opening at "١٢ م" is noon.
        if hour == 12 then opening ? 12 : 0 else hour + 12 end
      end
    end

    def guess_open(hour)
      return 12 if hour == 12
      return hour + 12 if hour.between?(1, 6)

      hour
    end

    # The first of the two readings (AM / PM) that closes at least three hours after opening.
    def guess_close(opens, hour, min)
      candidates = [ hour % 12, (hour % 12) + 12 ].map { |h| (h * 60) + min }
      candidates.min_by do |close|
        length = (close - opens) % 1440
        length >= 180 ? length : length + 1440
      end
    end
  end
end
