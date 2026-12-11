# frozen_string_literal: true

module EarthMetricTime
  # One instant on the single Earth clock: an immutable integer count of nanoseconds since
  # 1970-01-01T00:00:00Z (POSIX time), with the EMT calendar fields derived from it.
  #
  # There is no #year: the year number of an EMT date is the ISO week-numbering year and
  # is called #week_year. It differs from the Gregorian year around most New Years.
  class Instant
    include Comparable

    JD_UNIX_EPOCH = 2_440_588 # chronological Julian day number of 1970-01-01

    attr_reader :unix_ns, :unix_day, :ns_of_day, :week_year, :day, :weekday

    def initialize(unix_ns)
      @unix_ns = Calendar.int!(unix_ns, "unix_ns")
      @unix_day, @ns_of_day = @unix_ns.divmod(NS_PER_DAY)
      @weekday = Calendar.weekday_of_unix_day(@unix_day)
      @week_year = Calendar.civil_year(@unix_day - @weekday + 3) # year of this week's Thursday
      @day = @unix_day - Calendar.year_start(@week_year)
      @long_year = Calendar.long_year?(@week_year)
      freeze
    end

    # ---- constructors ----

    class << self
      def from_unix_ns(ns)
        new(ns)
      end

      def from_unix_us(us)
        new(Calendar.int!(us, "unix_us") * 1_000)
      end

      def from_unix_ms(ms)
        new(Calendar.int!(ms, "unix_ms") * 1_000_000)
      end

      def from_unix_seconds(seconds, nanos = 0)
        new(Calendar.int!(seconds, "seconds") * 1_000_000_000 + Calendar.int!(nanos, "nanos"))
      end

      def from_fields(week_year, day, ns_of_day = 0)
        new(Calendar.to_unix_ns(week_year, day, ns_of_day))
      end

      def from_mjd_day(mjd_day, ns_of_day = 0)
        Calendar.int!(ns_of_day, "ns_of_day")
        raise RangeError, "time of day out of range" unless ns_of_day >= 0 && ns_of_day < NS_PER_DAY

        new((Calendar.int!(mjd_day, "mjd_day") - MJD_UNIX_EPOCH) * NS_PER_DAY + ns_of_day)
      end

      # Reads (never sets) the system clock.
      def now
        from_time(::Time.now)
      end

      # Stamp ("2026@346.534"), restricted ("2026emt346.534") or day count ("mjd61384.534").
      # The result is the earliest nanosecond inside the interval the string names, so
      # parse(t.stamp(p)) == t for p >= 14 and parse(s).stamp(p) == s.
      def parse(string)
        new(Format.parse(string))
      end

      # As .parse, also accepting "2026%40346.534".
      def parse_url(string)
        new(Format.parse_url(string))
      end

      # Any Time-like object answering #to_i and #nsec (Time, ActiveSupport::TimeWithZone).
      # The zone is irrelevant: only the instant is read. Sub-nanosecond parts are truncated.
      def from_time(time)
        unless time.respond_to?(:to_i) && time.respond_to?(:nsec)
          raise TypeError, "expected a Time, got #{time.class}"
        end

        new(time.to_i * 1_000_000_000 + time.nsec)
      end

      # A Date is taken as that UTC day: the instant is its first nanosecond.
      # The day is identified by Julian day number, so the Date's calendar reform is irrelevant.
      def from_date(date)
        require "date"
        return from_datetime(date) if date.is_a?(::DateTime)
        raise TypeError, "expected a Date, got #{date.class}" unless date.is_a?(::Date)

        new((date.jd - JD_UNIX_EPOCH) * NS_PER_DAY)
      end

      # A DateTime carries an offset; it is normalised to UTC first. Truncated to the nanosecond.
      def from_datetime(datetime)
        require "date"
        raise TypeError, "expected a DateTime, got #{datetime.class}" unless datetime.is_a?(::DateTime)

        u = datetime.new_offset(0)
        ns = ((u.hour * 60 + u.min) * 60 + u.sec) * 1_000_000_000 +
             (u.sec_fraction * 1_000_000_000).floor # exact Rational -> Integer
        new((u.jd - JD_UNIX_EPOCH) * NS_PER_DAY + ns)
      end
    end

    # ---- fields ----

    def week
      @day / 7
    end

    # 0-3, or 4 for the leap week (days 364-370), which belongs to no quarter.
    def quarter
      @day / 91
    end

    def leap_week?
      @day >= 364
    end

    def long_year?
      @long_year
    end

    def mjd_day
      @unix_day + MJD_UNIX_EPOCH
    end

    # ---- 1-based display labels (SPEC section 3a); week, weekday and quarter above stay 0-based ----

    # 1-53, the ISO 8601 week number.
    def iso_week
      week + 1
    end

    # 1 = Monday ... 7 = Sunday.
    def iso_weekday
      @weekday + 1
    end

    # 1-4, or nil in the leap week.
    def quarter_number
      leap_week? ? nil : quarter + 1
    end

    # 1-13, or nil in the leap week.
    def week_of_quarter
      leap_week? ? nil : (@day % 91) / 7 + 1
    end

    # 1-13 (four-week moons, SPEC 3a draft 7), or nil in the leap week.
    def moon
      leap_week? ? nil : @day / 28 + 1
    end

    # 1-28, or nil in the leap week. Every moon starts on a Monday.
    def day_of_moon
      leap_week? ? nil : @day % 28 + 1
    end

    # "Monday" ... "Sunday".
    def weekday_name
      Words::WEEKDAYS[@weekday]
    end

    # { iso_week:, iso_weekday:, quarter_number:, week_of_quarter:, weekday_name:, leap_week:,
    #   moon:, day_of_moon: }
    def labels
      Words.labels(@week_year, @day)
    end

    def year_length
      @long_year ? 371 : 364
    end

    # Whole millidays elapsed today (0-999), truncated.
    def millidays
      @ns_of_day * 1000 / NS_PER_DAY
    end

    def unix_seconds
      @unix_ns / 1_000_000_000
    end

    def unix_ms
      @unix_ns / 1_000_000
    end

    def to_h
      {
        week_year: @week_year, day: @day, ns_of_day: @ns_of_day, weekday: @weekday,
        week: week, quarter: quarter, leap_week: leap_week?, long_year: long_year?,
        mjd_day: mjd_day, iso_week: iso_week, iso_weekday: iso_weekday,
        quarter_number: quarter_number, week_of_quarter: week_of_quarter, weekday_name: weekday_name,
        moon: moon, day_of_moon: day_of_moon
      }
    end

    def deconstruct_keys(_keys)
      to_h
    end

    # ---- written forms (SPEC section 3) ----

    # "2026@346.53412". Precision 0 gives the date alone.
    def stamp(precision = 5)
      Format.stamp(@week_year, @day, @ns_of_day, precision, "@")
    end

    # "2026@346"
    def date
      stamp(0)
    end

    # "2026emt346.53412": the only fallback where "@" is not allowed.
    def restricted(precision = 5)
      Format.stamp(@week_year, @day, @ns_of_day, precision, "emt")
    end

    # "2026%40346.53412": for a URL path or query. Never put a stamp after "//".
    def url(precision = 5)
      Format.stamp(@week_year, @day, @ns_of_day, precision, "%40")
    end

    # "@346.534": DISPLAY ONLY. Never stored, exchanged or parsed.
    def short(precision = 3)
      Format.short(@day, @ns_of_day, precision)
    end

    # "534emt", "534.12emt": the time alone. Precision is at least 3.
    def time(precision = 3)
      Format.time(@ns_of_day, precision)
    end

    # The time alone as spoken in English: "five thirty-four E M T" (whole millidays, truncated).
    def spoken
      Format.spoken(millidays)
    end

    # ".534": clock faces only.
    def clock(precision = 3)
      Format.clock(@ns_of_day, precision)
    end

    # "mjd61384.53412": the true Modified Julian Date, truncated toward minus infinity.
    def mjd(precision = 5)
      Format.mjd(@unix_ns, precision)
    end

    # The date in English words (SPEC section 3a), for this instant's day:
    #   words           # => "the 11th Thursday of Q4 2026"
    #   words(:season)  # => "the 11th Thursday of Fall 2026"
    #   words(:year)    # => "the 50th Thursday of 2026"
    #   words(:week)    # => "Thursday of week 50, 2026"
    #   words(:day)     # => "2026 day 346"
    #   words(:moon)    # => "moon 13, day 11, 2026"
    #   words(:display) # => "Thursday · week 50 · Q4"
    def words(style = :quarter)
      Words.words(@week_year, @day, style)
    end

    def to_s
      stamp(5)
    end

    def inspect
      "#<EarthMetricTime::Instant #{stamp(9)}>"
    end

    # ---- arithmetic ----

    def +(other)
      Instant.new(@unix_ns + Duration.coerce!(other).ns)
    end

    # Instant - Duration -> Instant; Instant - Instant -> Duration.
    def -(other)
      return Duration.new(@unix_ns - other.unix_ns) if other.is_a?(Instant)

      Instant.new(@unix_ns - Duration.coerce!(other).ns)
    end

    def plus_ns(n)
      Instant.new(@unix_ns + Calendar.int!(n, "ns"))
    end

    def plus_days(n)
      Instant.new(@unix_ns + Calendar.int!(n, "days") * NS_PER_DAY)
    end

    def plus_weeks(n)
      plus_days(Calendar.int!(n, "weeks") * 7)
    end

    def plus_millidays(n)
      Instant.new(@unix_ns + Calendar.int!(n, "millidays") * 86_400_000_000)
    end

    # Same day number and time of day, n week-years on. A leap-week day that lands in a short
    # year clamps to day 363 (overflow: :clamp, the default) or raises RangeError (overflow: :raise).
    def plus_years(n, overflow: :clamp)
      y, d = Calendar.plus_years(@week_year, @day, n, overflow: overflow)
      Instant.from_fields(y, d, @ns_of_day)
    end

    def start_of_day
      Instant.new(@unix_day * NS_PER_DAY)
    end

    def start_of_week
      Instant.new((@unix_day - @weekday) * NS_PER_DAY)
    end

    def start_of_week_year
      Instant.new((@unix_day - @day) * NS_PER_DAY)
    end

    def <=>(other)
      other.is_a?(Instant) ? @unix_ns <=> other.unix_ns : nil
    end

    def eql?(other)
      other.is_a?(Instant) && @unix_ns == other.unix_ns
    end

    def hash
      [Instant, @unix_ns].hash
    end

    # ---- to the platform's types (always through the instant) ----

    # A UTC ::Time with full nanosecond precision.
    def to_time
      secs, nanos = @unix_ns.divmod(1_000_000_000)
      ::Time.at(secs, nanos, :nsec).utc
    end

    # The UTC day as a proleptic-Gregorian ::Date. The time of day is dropped.
    def to_date
      require "date"
      ::Date.jd(@unix_day + JD_UNIX_EPOCH, ::Date::GREGORIAN)
    end

    # A UTC (offset 0) proleptic-Gregorian ::DateTime with full nanosecond precision.
    def to_datetime
      require "date"
      secs, nanos = @ns_of_day.divmod(1_000_000_000)
      mins, s = secs.divmod(60)
      h, m = mins.divmod(60)
      ::DateTime.jd(@unix_day + JD_UNIX_EPOCH, h, m, s + Rational(nanos, 1_000_000_000), 0, ::Date::GREGORIAN)
    end
  end
end
