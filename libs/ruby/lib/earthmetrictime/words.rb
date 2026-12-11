# frozen_string_literal: true

module EarthMetricTime
  # SPEC section 3a: 1-based display labels, dates in words (English) and their strict reading,
  # and weekday recurrences. A port of labels / words / parse_words / nth_weekday_of_quarter /
  # nth_weekday_of_year / next_quarterly in reference/emt_ref.py.
  #
  # Day numbers count from 0 (they measure days elapsed); weeks, weekdays and quarters are
  # labels and count from 1 here. The leap week (days 364-370) has no quarter.
  module Words
    WEEKDAYS = %w[Monday Tuesday Wednesday Thursday Friday Saturday Sunday].freeze
    SEASONS = %w[Winter Spring Summer Fall].freeze
    STYLES = %i[day quarter season year week moon display].freeze

    W_YEAR = "(-?[0-9]{4,})"
    W_WD = "(#{WEEKDAYS.join('|')})"
    W_ORD = "([1-9][0-9]?)(st|nd|rd|th)"
    PATTERNS = [
      [:day, /\A#{W_YEAR} day ([0-9]{3})\z/],
      [:quarter, /\Athe #{W_ORD} #{W_WD} of Q([1-4]) #{W_YEAR}\z/],
      [:season, /\Athe #{W_ORD} #{W_WD} of (Winter|Spring|Summer|Fall|Autumn) #{W_YEAR}\z/],
      [:year, /\Athe #{W_ORD} #{W_WD} of #{W_YEAR}\z/],
      [:week, /\A#{W_WD} of week ([1-9][0-9]?), #{W_YEAR}\z/],
      [:leap, /\Aleap #{W_WD} #{W_YEAR}\z/],
      [:moon, /\Amoon ([1-9][0-9]?), day ([1-9][0-9]?), #{W_YEAR}\z/]
    ].map { |k, rx| [k, rx.freeze] }.freeze

    module_function

    # 1 -> "1st", 11 -> "11th", 22 -> "22nd".
    def ordinal(n)
      Calendar.int!(n, "n")
      suffix = if (10..20).cover?(n % 100) then "th"
               else { 1 => "st", 2 => "nd", 3 => "rd" }.fetch(n % 10, "th")
               end
      "#{n}#{suffix}"
    end

    # Display labels of a day of a week-year. quarter_number, week_of_quarter, moon and
    # day_of_moon are nil in the leap week.
    def labels(week_year, day)
      Calendar.int!(week_year, "week_year")
      Calendar.int!(day, "day")
      unless day >= 0 && day < Calendar.year_length(week_year)
        raise RangeError, "day #{day} out of range for week-year #{week_year}"
      end

      leap = day >= 364
      {
        iso_week: day / 7 + 1, iso_weekday: day % 7 + 1,
        quarter_number: leap ? nil : day / 91 + 1,
        week_of_quarter: leap ? nil : (day % 91) / 7 + 1,
        weekday_name: WEEKDAYS[day % 7], leap_week: leap,
        # draft 7: optional four-week moons (1-13) and the day of the moon (1-28)
        moon: leap ? nil : day / 28 + 1,
        day_of_moon: leap ? nil : day % 28 + 1
      }
    end

    # The English written-out form. style: :day, :quarter (default), :season, :year, :week, :moon,
    # :display. In the leap week :quarter, :season and :moon write "leap Thursday 2026".
    def words(week_year, day, style = :quarter)
      style = style.to_sym if style.is_a?(String)
      raise ArgumentError, "unknown style #{style.inspect}; one of #{STYLES.inspect}" unless STYLES.include?(style)

      l = labels(week_year, day)
      wd = l[:weekday_name]
      y = Format.week_year_digits(week_year)
      case style
      when :day then "#{y} day #{day.to_s.rjust(3, '0')}"
      when :display
        l[:leap_week] ? "#{wd} · leap week" : "#{wd} · week #{l[:iso_week]} · Q#{l[:quarter_number]}"
      when :year then "the #{ordinal(l[:iso_week])} #{wd} of #{y}"
      when :week then "#{wd} of week #{l[:iso_week]}, #{y}"
      when :moon
        l[:leap_week] ? "leap #{wd} #{y}" : "moon #{l[:moon]}, day #{l[:day_of_moon]}, #{y}"
      else # :quarter, :season
        if l[:leap_week]
          "leap #{wd} #{y}"
        else
          q = style == :quarter ? "Q#{l[:quarter_number]}" : SEASONS[l[:quarter_number] - 1]
          "the #{ordinal(l[:week_of_quarter])} #{wd} of #{q} #{y}"
        end
      end
    end

    # Strict inverse of #words -> [week_year, day]. Exact casing and spacing; the ordinal suffix
    # must be the right one for its number; "Autumn" is read as well as "Fall".
    # Raises ParseError for anything else.
    def parse(s)
      Format.string!(s)
      PATTERNS.each do |kind, rx|
        m = rx.match(s)
        next unless m

        y, d = read(kind, m.captures, s)
        raise ParseError, "no such day in that year: #{s.inspect}" unless d >= 0 && d < Calendar.year_length(y)

        return [y, d]
      end
      raise ParseError, "not an Earth Metric Time date in words: #{s.inspect}"
    end

    def read(kind, g, s)
      case kind
      when :day then [year_of(g[0], s), Integer(g[1], 10)]
      when :leap then [year_of(g[1], s), 364 + WEEKDAYS.index(g[0])]
      when :week then [year_of(g[2], s), (Integer(g[1], 10) - 1) * 7 + WEEKDAYS.index(g[0])]
      when :moon
        mo = Integer(g[0], 10)
        dm = Integer(g[1], 10)
        raise ParseError, "a year has 13 moons of 28 days: #{s.inspect}" unless (1..13).cover?(mo) && (1..28).cover?(dm)

        [year_of(g[2], s), (mo - 1) * 28 + dm - 1]
      else
        n = Integer(g[0], 10)
        raise ParseError, "wrong ordinal suffix in #{s.inspect}" unless ordinal(n) == "#{n}#{g[1]}"

        w = WEEKDAYS.index(g[2])
        return [year_of(g[3], s), (n - 1) * 7 + w] if kind == :year

        q = kind == :quarter ? Integer(g[3], 10) - 1 : [*SEASONS, "Autumn"].index(g[3]).clamp(0, 3)
        raise ParseError, "a quarter has 13 weeks: #{s.inspect}" if n > 13

        [year_of(g[4], s), q * 91 + (n - 1) * 7 + w]
      end
    end
    private_class_method :read

    def year_of(digits, s)
      bare = digits.delete_prefix("-")
      if (digits.start_with?("-") && Integer(bare, 10).zero?) || (bare.length > 4 && bare.start_with?("0"))
        raise ParseError, "non-canonical year in #{s.inspect}"
      end

      Integer(digits, 10)
    end
    private_class_method :year_of

    # Day number of the nth (1..13, or -1..-13 counting from the end) weekday (1 = Monday) of a
    # quarter (1..4). The same every year: the leap week is outside every quarter.
    def nth_weekday_of_quarter(week_year, quarter_number, n, iso_weekday)
      Calendar.int!(week_year, "week_year")
      Calendar.int!(quarter_number, "quarter_number")
      Calendar.int!(n, "n")
      Calendar.int!(iso_weekday, "iso_weekday")
      unless (1..4).cover?(quarter_number) && (1..7).cover?(iso_weekday) && n != 0 && (-13..13).cover?(n)
        raise RangeError, "out of range: quarter 1..4, n 1..13 or -13..-1, iso_weekday 1..7"
      end

      week = n.positive? ? n - 1 : 13 + n
      (quarter_number - 1) * 91 + week * 7 + iso_weekday - 1
    end

    # Day number of the nth (1..52 or 53, or negative from the end) weekday of a week-year.
    def nth_weekday_of_year(week_year, n, iso_weekday)
      Calendar.int!(n, "n")
      Calendar.int!(iso_weekday, "iso_weekday")
      weeks = Calendar.year_length(week_year) / 7
      unless (1..7).cover?(iso_weekday) && n != 0 && (-weeks..weeks).cover?(n)
        raise RangeError, "out of range: n 1..#{weeks} or -#{weeks}..-1, iso_weekday 1..7"
      end

      week = n.positive? ? n - 1 : weeks + n
      week * 7 + iso_weekday - 1
    end

    # Unix ns of the start (00:00 UTC) of the next nth-weekday-of-the-quarter strictly after
    # after_ns.
    def next_quarterly(after_ns, n, iso_weekday)
      Calendar.int!(after_ns, "after_ns")
      y = Instant.new(after_ns).week_year
      [y, y + 1].each do |yy|
        (1..4).each do |q|
          t = Calendar.to_unix_ns(yy, nth_weekday_of_quarter(yy, q, n, iso_weekday))
          return t if t > after_ns
        end
      end
      raise "unreachable"
    end
  end
end
