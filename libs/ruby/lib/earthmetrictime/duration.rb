# frozen_string_literal: true

module EarthMetricTime
  # An exact length of time in integer nanoseconds, written in decimal days.
  # There is deliberately no year-length unit (SPEC section 2, "Year arithmetic").
  class Duration
    include Comparable

    UNITS = { "d" => 1, "md" => 1000, "ud" => 1_000_000, "µd" => 1_000_000 }.freeze

    attr_reader :ns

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
