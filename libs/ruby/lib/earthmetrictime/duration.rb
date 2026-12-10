# frozen_string_literal: true

module EarthMetricTime
  # An exact length of time in integer nanoseconds, written in decimal days.
  # There is deliberately no year-length unit (SPEC section 2, "Year arithmetic").
  class Duration
    include Comparable

    UNITS = { "d" => 1, "md" => 1000, "ud" => 1_000_000, "µd" => 1_000_000 }.freeze

    # -?DIGITS[.DIGITS](d|md|ud|µd): ASCII digits only, 1-18 fraction digits, whole string.
    # The micro sign is U+00B5, written as an escape so that the pattern does not depend on
    # this file's encoding.
    PATTERN = /\A(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|md|ud|\u00B5d)\z/.freeze

    attr_reader :ns

    # "0.0625d", "62.5md", "10ud" ("10µd"), "-1.5d" -> Duration. Strict (SPEC section 3, draft 3):
    # no whitespace, no "+", no leading zeros beyond a single 0, at most 18 fraction digits.
    # The result is whole nanoseconds found by the same rule as for instants, applied to the
    # magnitude (draft 5): the smallest magnitude inside the written interval, else truncated
    # toward zero. So Duration.parse(s).format(unit, p) == s, and 14 fraction digits of a day
    # carry a nanosecond duration exactly. Raises ParseError otherwise.
    def self.parse(string)
      new(parse_ns(string))
    end

    # As .parse, returning the signed Integer nanoseconds.
    def self.parse_ns(string)
      raise ParseError, "expected a String, got #{string.class}" unless string.is_a?(String)
      raise ParseError, "string is not validly encoded" unless string.valid_encoding?

      # Compare in UTF-8 whatever encoding the caller's string carries ("10µd" in ISO-8859-1
      # is the same text). Anything that cannot be transcoded is not a duration.
      text = begin
        string.encoding == Encoding::UTF_8 || string.ascii_only? ? string : string.encode(Encoding::UTF_8)
      rescue EncodingError
        raise ParseError, "not an Earth Metric Time duration: #{string.inspect}"
      end
      m = PATTERN.match(text)
      raise ParseError, "not an Earth Metric Time duration: #{string.inspect}" unless m

      sign, n, f, unit = m.captures
      f ||= ""
      raise ParseError, "non-canonical duration #{string.inspect}" if n.length > 1 && n.start_with?("0")

      # The earliest rule on the non-negative magnitude, then the sign.
      magnitude = Format.earliest(Integer(n + f, 10), UNITS.fetch(unit) * 10**f.length)
      sign.empty? ? magnitude : -magnitude
    end

    def initialize(ns)
      @ns = Calendar.int!(ns, "ns")
      freeze
    end

    def self.ns(n)
      new(n)
    end

    def self.days(n)
      new(Calendar.int!(n, "days") * NS_PER_DAY)
    end

    def self.weeks(n)
      new(Calendar.int!(n, "weeks") * 7 * NS_PER_DAY)
    end

    # 1 milliday = 86.4 s exactly.
    def self.millidays(n)
      new(Calendar.int!(n, "millidays") * 86_400_000_000)
    end

    # 1 microday = 86.4 ms exactly.
    def self.microdays(n)
      new(Calendar.int!(n, "microdays") * 86_400_000)
    end

    def self.seconds(n)
      new(Calendar.int!(n, "seconds") * 1_000_000_000)
    end

    # Decimal days ("0.062d"), millidays ("62.500md") or microdays ("62500ud").
    # unit: :d, :md, :ud (or "µd", which is written "ud"). Truncated toward zero.
    def format(unit = :d, precision = 3)
      mult = UNITS.fetch(unit.to_s) { raise ArgumentError, "unknown unit #{unit.inspect}" }
      Format.precision!(precision)
      pow = 10**precision
      units = @ns.abs * mult * pow / NS_PER_DAY
      whole, frac = units.divmod(pow)
      sign = @ns.negative? && units.positive? ? "-" : ""
      suffix = unit.to_s == "µd" ? "ud" : unit.to_s
      "#{sign}#{whole}" + (precision.zero? ? "" : ".#{frac.to_s.rjust(precision, '0')}") + suffix
    end

    def to_s
      format(:d, 3)
    end

    def inspect
      "#<EarthMetricTime::Duration #{format(:d, 9)} (#{@ns} ns)>"
    end

    def +(other)
      Duration.new(@ns + Duration.coerce!(other).ns)
    end

    def -(other)
      Duration.new(@ns - Duration.coerce!(other).ns)
    end

    def -@
      Duration.new(-@ns)
    end

    def *(other)
      Duration.new(@ns * Calendar.int!(other, "multiplier"))
    end

    def abs
      Duration.new(@ns.abs)
    end

    def <=>(other)
      other.is_a?(Duration) ? @ns <=> other.ns : nil
    end

    def eql?(other)
      other.is_a?(Duration) && @ns == other.ns
    end

    def hash
      [Duration, @ns].hash
    end

    def self.coerce!(value)
      return value if value.is_a?(Duration)

      raise TypeError, "expected an EarthMetricTime::Duration, got #{value.class}"
    end
  end
end
