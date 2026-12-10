# frozen_string_literal: true

module EarthMetricTime
  # Formatting and strict parsing on integer nanoseconds. Fractions are truncated, never rounded.
  module Format
    STAMP = /\A(-?)([0-9]{4,})(@|emt)([0-9]{3})(?:\.([0-9]{1,18}))?\z/.freeze
    MJD = /\A(?:mjd|MJD ?)(-?)([0-9]+)(?:\.([0-9]{1,18}))?\z/.freeze
    TIME = /\A([0-9]{3})(?:\.([0-9]{1,15}))?(?:emt| EMT)\z/.freeze
    # Anything shaped like a stamp, valid day or not. See EarthMetricTime.stamp_like?.
    STAMP_LIKE = /\A-?[0-9]{4,}@[0-9]{3}(?:\.[0-9]+)?\z/.freeze

    module_function

    def precision!(precision, min = 0)
      Calendar.int!(precision, "precision")
      unless precision >= min && precision <= MAX_FRACTION_DIGITS
        raise ArgumentError, "precision must be #{min}..#{MAX_FRACTION_DIGITS}, got #{precision}"
      end

      precision
    end

    def frac_digits(ns_of_day, precision)
      return "" if precision.zero?

      (ns_of_day * 10**precision / NS_PER_DAY).to_s.rjust(precision, "0")
    end

    def week_year_digits(week_year)
      (week_year.negative? ? "-" : "") + week_year.abs.to_s.rjust(4, "0")
    end

    def stamp(week_year, day, ns_of_day, precision, sep)
      precision!(precision)
      s = "#{week_year_digits(week_year)}#{sep}#{day.to_s.rjust(3, '0')}"
      precision.zero? ? s : "#{s}.#{frac_digits(ns_of_day, precision)}"
    end

    def short(day, ns_of_day, precision)
      precision!(precision)
      s = "@#{day.to_s.rjust(3, '0')}"
      precision.zero? ? s : "#{s}.#{frac_digits(ns_of_day, precision)}"
    end

    def time(ns_of_day, precision)
      precision!(precision, 3)
      d = frac_digits(ns_of_day, precision)
      d[0, 3] + (precision > 3 ? ".#{d[3..-1]}" : "") + "emt"
    end

    def clock(ns_of_day, precision)
      precision!(precision, 1)
      ".#{frac_digits(ns_of_day, precision)}"
    end

    def mjd(unix_ns, precision)
      precision!(precision)
      units = (unix_ns + MJD_UNIX_EPOCH * NS_PER_DAY) * 10**precision / NS_PER_DAY # floor
      sign = units.negative? ? "-" : ""
      whole, frac = units.abs.divmod(10**precision)
      "mjd#{sign}#{whole}" + (precision.zero? ? "" : ".#{frac.to_s.rjust(precision, '0')}")
    end

    # The earliest whole nanosecond inside [units/scale, (units+1)/scale) days; if that
    # interval is narrower than a nanosecond and contains none, the floor of its start.
    # (SPEC section 3, draft 2.) Hence format(parse(s), p) == s, and parse(format(t, p)) == t
    # once p >= 14.
    def earliest(units, scale)
      c = -((-units * NS_PER_DAY) / scale) # ceiling of the interval start (Integer#/ floors)
      c * scale < (units + 1) * NS_PER_DAY ? c : units * NS_PER_DAY / scale
    end

    ONES = %w[zero one two three four five six seven eight nine ten eleven twelve thirteen
              fourteen fifteen sixteen seventeen eighteen nineteen].freeze
    TENS = %w[_ _ twenty thirty forty fifty sixty seventy eighty ninety].freeze

    # English spoken form of a three-digit time (SPEC section 3, draft 4): 534 -> "five thirty-four
    # E M T". The first digit as a word, then the last two digits as a number: "00" is "hundred",
    # "0n" is "oh n".
    def spoken(millidays)
      Calendar.int!(millidays, "millidays")
      raise RangeError, "millidays out of range (0..999): #{millidays}" unless millidays >= 0 && millidays <= 999

      h, r = millidays.divmod(100)
      tail =
        if r.zero? then "hundred"
        elsif r < 10 then "oh #{ONES[r]}"
        elsif r < 20 then ONES[r]
        else TENS[r / 10] + ((r % 10).zero? ? "" : "-#{ONES[r % 10]}")
        end
      "#{ONES[h]} #{tail} E M T"
    end

    def frac_to_ns(digits)
      return 0 if digits.nil? || digits.empty?

      earliest(Integer(digits, 10), 10**digits.length)
    end

    def string!(s)
      raise ParseError, "expected a String, got #{s.class}" unless s.is_a?(String)
      raise ParseError, "string is not validly encoded" unless s.valid_encoding?

      s
    end

    # Stamp, restricted form or MJD -> unix ns: the earliest nanosecond inside the named
    # interval (see #earliest).
    def parse(s)
      string!(s)
      if (m = STAMP.match(s))
        sign, y, _sep, d, f = m.captures
        if (y.length > 4 && y.start_with?("0")) || (!sign.empty? && Integer(y, 10).zero?)
          raise ParseError, "non-canonical year in #{s.inspect}"
        end

        week_year = sign.empty? ? Integer(y, 10) : -Integer(y, 10)
        begin
          return Calendar.to_unix_ns(week_year, Integer(d, 10), frac_to_ns(f))
        rescue RangeError => e
          raise ParseError, "#{e.message} in #{s.inspect}"
        end
      end
      if (m = MJD.match(s))
        sign, n, f = m.captures
        f ||= ""
        raise ParseError, "non-canonical day count in #{s.inspect}" if n.length > 1 && n.start_with?("0")

        units = Integer(n + f, 10)
        unless sign.empty?
          raise ParseError, "negative zero in #{s.inspect}" if units.zero?

          units = -units
        end
        return earliest(units, 10**f.length) - MJD_UNIX_EPOCH * NS_PER_DAY
      end
      raise ParseError, "not an Earth Metric Time string: #{s.inspect}"
    end

    # Accepts the '%40' spelling as well as '@'. Only the first '%40' is replaced.
    def parse_url(s)
      parse(string!(s).sub("%40", "@"))
    end

    # '534emt', '534.12emt', '534 EMT' -> ns of day.
    def parse_time(s)
      m = TIME.match(string!(s))
      raise ParseError, "not an Earth Metric Time time of day: #{s.inspect}" unless m

      frac_to_ns(m[1] + (m[2] || ""))
    end
  end
end
