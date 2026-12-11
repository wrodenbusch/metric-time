# frozen_string_literal: true

module EarthMetricTime
  NS_PER_DAY = 86_400_000_000_000
  MJD_UNIX_EPOCH = 40_587 # MJD of 1970-01-01
  MAX_FRACTION_DIGITS = 18

  # Named units of duration (SPEC section 3b), in integer nanoseconds.
  DAY = NS_PER_DAY                      # d
  DECIDAY = NS_PER_DAY / 10             # dd   8 640 000 000 000 ns = 2 h 24 min
  CENTIDAY = NS_PER_DAY / 100           # cd     864 000 000 000 ns = 14 min 24 s
  MILLIDAY = NS_PER_DAY / 1000          # md      86 400 000 000 ns = 86.4 s
  MICRODAY = NS_PER_DAY / 1_000_000     # ud          86 400 000 ns = 0.0864 s
  # [constant name, symbol, nanoseconds], largest first.
  UNITS = [["DAY", "d", DAY], ["DECIDAY", "dd", DECIDAY], ["CENTIDAY", "cd", CENTIDAY],
           ["MILLIDAY", "md", MILLIDAY], ["MICRODAY", "ud", MICRODAY]].map(&:freeze).freeze

  # Raised for any string that is not a valid Earth Metric Time form.
  class ParseError < ArgumentError; end

  # Pure integer calendar arithmetic, a line-for-line port of reference/emt_ref.py.
  # Ruby's Integer#/ and Integer#% already floor, which is what SPEC section 2 requires;
  # every entry point insists on Integer so that a Float or Rational can never leak in.
  module Calendar
    module_function

    def int!(value, name)
      return value if value.is_a?(Integer)

      raise TypeError, "#{name} must be an Integer, got #{value.class}"
    end

    # Days since 1970-01-01 of a proleptic Gregorian date.
    def days_from_civil(y, m, d)
      y -= 1 if m <= 2
      era = y / 400
      yoe = y - era * 400
      doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
      doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
      era * 146_097 + doe - 719_468
    end

    # Proleptic Gregorian year containing a day (days since 1970-01-01).
    def civil_year(unix_day)
      z = unix_day + 719_468
      era = z / 146_097
      doe = z - era * 146_097
      yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
      doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
      mp = (5 * doy + 2) / 153
      m = mp + (mp < 10 ? 3 : -9)
      yoe + era * 400 + (m <= 2 ? 1 : 0)
    end

    # 0 = Monday ... 6 = Sunday; 1970-01-01 was a Thursday.
    def weekday_of_unix_day(unix_day)
      (unix_day + 3) % 7
    end

    # Unix day of day 0 of a week-year: the Monday of the week containing 4 January.
    def year_start(week_year)
      jan4 = days_from_civil(int!(week_year, "week_year"), 1, 4)
      jan4 - weekday_of_unix_day(jan4)
    end

    # 364 or 371.
    def year_length(week_year)
      year_start(week_year + 1) - year_start(week_year)
    end

    def long_year?(week_year)
      year_length(week_year) == 371
    end

    def to_unix_ns(week_year, day, ns_of_day = 0)
      int!(week_year, "week_year")
      int!(day, "day")
      int!(ns_of_day, "ns_of_day")
      unless day >= 0 && day < year_length(week_year)
        raise RangeError, "day #{day} out of range for week-year #{week_year}"
      end
      raise RangeError, "time of day out of range" unless ns_of_day >= 0 && ns_of_day < NS_PER_DAY

      (year_start(week_year) + day) * NS_PER_DAY + ns_of_day
    end

    # Same day number n years on -> [week_year, day]. A leap-week day (364-370) landing in a
    # short year clamps to day 363 (overflow: :clamp) or raises RangeError (overflow: :raise).
    def plus_years(week_year, day, n, overflow: :clamp)
      unless %i[clamp raise].include?(overflow)
        raise ArgumentError, "overflow must be :clamp or :raise"
      end

      y = int!(week_year, "week_year") + int!(n, "years")
      if int!(day, "day") >= year_length(y)
        raise RangeError, "no day #{day} in week-year #{y}" unless overflow == :clamp

        day = 363
      end
      [y, day]
    end
  end
end
