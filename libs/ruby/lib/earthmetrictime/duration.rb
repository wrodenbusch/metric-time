# frozen_string_literal: true

module EarthMetricTime
  # An exact length of time in integer nanoseconds, written in decimal days.
  # There is deliberately no year-length unit (SPEC section 2, "Year arithmetic").
  class Duration
    include Comparable

    # Unit symbol -> units per day. (EarthMetricTime::UNITS lists the five named units in ns.)
    UNITS = { "d" => 1, "dd" => 10, "cd" => 100, "md" => 1000, "ud" => 1_000_000, "µd" => 1_000_000 }.freeze

    # Names in words (SPEC section 3b): [singular, plural]. The everyday short names have one form.
    FORMAL_NAMES = { "d" => %w[day days], "dd" => %w[deciday decidays], "cd" => %w[centiday centidays],
                     "md" => %w[milliday millidays], "ud" => %w[microday microdays] }.freeze
    SHORT_NAMES = { "d" => %w[day days], "dd" => %w[deci deci], "cd" => %w[centi centi],
                    "md" => %w[milli milli], "ud" => %w[micro micro] }.freeze
    # word -> [symbol, :one | :many | :any]
    WORD_UNITS = [FORMAL_NAMES, SHORT_NAMES].each_with_object({}) do |names, h|
      names.each do |sym, (one, many)|
        h[one] ||= [sym, :one]
        h[many] = [sym, one == many ? :any : :many]
      end
    end.freeze
    WORDS_PATTERN = /\A(-?[0-9]+(?:\.[0-9]{1,18})?) ([a-z]+)\z/.freeze

    # -?DIGITS[.DIGITS](d|dd|cd|md|ud|µd): ASCII digits only, 1-18 fraction digits, whole string.
    # The micro sign is U+00B5, written as an escape so that the pattern does not depend on
    # this file's encoding.
    PATTERN = /\A(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|dd|cd|md|ud|\u00B5d)\z/.freeze

    attr_reader :ns

    # "0.0625d", "2cd", "1dd", "62.5md", "10ud" ("10µd"), "-1.5d" -> Duration. Strict (SPEC section 3, draft 3):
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

    # "2 centi", "1 deciday", "0.5 days" -> Duration: the strict inverse of #words (SPEC 3b).
    # Lower case, one space; the singular only with the number exactly 1 or -1, the plural never
    # with it; the short names (deci, centi, milli, micro) have one form. Same earliest rule as .parse.
    def self.parse_words(string)
      new(parse_words_ns(string))
    end

    # As .parse_words, returning the signed Integer nanoseconds.
    def self.parse_words_ns(string)
      raise ParseError, "expected a String, got #{string.class}" unless string.is_a?(String)
      raise ParseError, "string is not validly encoded" unless string.valid_encoding?

      m = WORDS_PATTERN.match(string)
      unit = m && WORD_UNITS[m[2]]
      raise ParseError, "not an Earth Metric Time duration in words: #{string.inspect}" unless unit

      num = m[1]
      sym, number = unit
      one = num.delete_prefix("-") == "1"
      raise ParseError, "singular unit name needs the number 1: #{string.inspect}" if number == :one && !one
      raise ParseError, "plural unit name with the number 1: #{string.inspect}" if number == :many && one

      parse_ns(num + sym)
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

    # 1 deciday = 2 h 24 min exactly.
    def self.decidays(n)
      new(Calendar.int!(n, "decidays") * DECIDAY)
    end

    # 1 centiday = 14 min 24 s exactly.
    def self.centidays(n)
      new(Calendar.int!(n, "centidays") * CENTIDAY)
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

    # Decimal days ("0.062d"), decidays ("0.625dd"), centidays ("6.25cd"), millidays ("62.500md")
    # or microdays ("62500ud"). unit: :d, :dd, :cd, :md, :ud (or "µd", which is written "ud").
    # Truncated toward zero. The default (days, 3 digits) is unchanged.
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

    # In words (SPEC 3b): "2 centi" (style :short, the everyday form) or "2 centidays" (:formal).
    # The number is exactly #format's number (truncated toward zero, +precision+ decimals, default
    # 0); the name is singular only when that number is exactly 1 or -1. unit :auto (default) is the
    # largest unit of which the duration holds one whole (:d, :dd, :cd, :md, else :ud), so
    # 30 minutes is "2 centi".
    def words(unit = :auto, style: :short, precision: 0)
      names = { short: SHORT_NAMES, formal: FORMAL_NAMES }.fetch(style.to_sym) do
        raise ArgumentError, "unknown style #{style.inspect}; :short or :formal"
      end
      sym = unit.to_s == "auto" ? auto_unit : unit.to_s
      sym = "ud" if sym == "µd"
      raise ArgumentError, "unknown unit #{unit.inspect}" unless names.key?(sym)

      num = format(sym, precision).delete_suffix(sym)
      one, many = names.fetch(sym)
      "#{num} #{num.delete_prefix('-') == '1' ? one : many}"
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

    def auto_unit
      found = EarthMetricTime::UNITS.find { |_, _, size| @ns.abs >= size }
      found ? found[1] : "ud"
    end
    private :auto_unit

    def self.coerce!(value)
      return value if value.is_a?(Duration)

      raise TypeError, "expected an EarthMetricTime::Duration, got #{value.class}"
    end
  end
end
