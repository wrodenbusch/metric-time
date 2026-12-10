# frozen_string_literal: true

require "test_helper"

class CoreTest < Minitest::Test
  E = EarthMetricTime
  T = E::Instant.parse("2026@346.534")

  def test_there_is_no_bare_year
    refute_respond_to T, :year
    refute_includes T.to_h.keys, :year
    refute_respond_to E, :year
    assert_equal 2026, T.week_year
    # 1 January 2027 is 2026@368: the week-year is not the Gregorian year.
    assert_equal "2026@368", E.at(Time.utc(2027, 1, 1)).date
  end

  def test_immutable_and_value_semantics
    assert_predicate T, :frozen?
    assert_predicate E::Duration.days(1), :frozen?
    same = E::Instant.from_unix_ns(T.unix_ns)
    assert_equal T, same
    assert T.eql?(same)
    assert_equal T.hash, same.hash
    assert_equal 1, { T => 1 }[same]
    assert_operator T, :<, T.plus_ns(1)
    refute_equal T, T.unix_ns
  end

  def test_no_floats_anywhere
    assert_raises(TypeError) { E::Instant.new(1.0e18) }
    assert_raises(TypeError) { E::Instant.new(Rational(1, 2)) }
    assert_raises(TypeError) { E::Instant.new("0") }
    assert_raises(TypeError) { E::Instant.from_unix_ms(1.5) }
    assert_raises(TypeError) { E::Instant.from_fields(2026.0, 1) }
    assert_raises(TypeError) { E::Duration.new(0.5) }
    assert_raises(TypeError) { T.plus_days(0.5) }
    assert_raises(TypeError) { T.stamp(3.0) }
    assert_raises(TypeError) { T + 5 }
    assert_raises(TypeError) { E.at(0) }
  end

  def test_field_ranges_are_checked
    assert_raises(RangeError) { E::Instant.from_fields(2025, 364) }
    assert_raises(RangeError) { E::Instant.from_fields(2026, -1) }
    assert_raises(RangeError) { E::Instant.from_fields(2026, 0, E::NS_PER_DAY) }
    assert_raises(RangeError) { E::Instant.from_fields(2026, 0, -1) }
    assert_equal 370, E::Instant.from_fields(2026, 370).day
  end

  def test_precision_limits
    assert_raises(ArgumentError) { T.stamp(19) }
    assert_raises(ArgumentError) { T.stamp(-1) }
    assert_raises(ArgumentError) { T.time(2) }
    assert_raises(ArgumentError) { T.clock(0) }
    assert_equal "2026@346.534000000000000000", T.stamp(18)
    assert_equal "534.000000000000000emt", T.time(18)
    assert_raises(ArgumentError) { E::Duration.days(1).format(:years) }
  end

  def test_truncation_never_rounds
    last = E::Instant.parse("2026@346").plus_ns(E::NS_PER_DAY - 1)
    assert_equal "2026@346.999", last.stamp(3)
    assert_equal "2026@346.9", last.stamp(1)
    assert_equal "999emt", last.time
    assert_equal ".9", last.clock(1)
    assert_equal 999, last.millidays
  end

  def test_parse_rejects_non_strings_and_bad_encodings
    assert_raises(E::ParseError) { E.parse(nil) }
    assert_raises(E::ParseError) { E.parse(2026) }
    assert_raises(E::ParseError) { E.parse("2026@346\xFF".dup.force_encoding("UTF-8")) }
    assert_raises(E::ParseError) { E.parse_time(nil) }
    assert_kind_of ArgumentError, E::ParseError.new
  end

  def test_parse_url_replaces_only_the_first_escape
    assert_raises(E::ParseError) { E.parse_url("2026%40346%40.534") }
    assert_raises(E::ParseError) { E.parse_url("2026%2540346") }
  end

  def test_arithmetic
    assert_equal "2026@347.534", T.plus_days(1).stamp(3)
    assert_equal "2026@353.534", T.plus_weeks(1).stamp(3)
    assert_equal "2026@346.535", T.plus_millidays(1).stamp(3)
    assert_equal "2026@346.596", (T + E::Duration.millidays(62) + E::Duration.microdays(500)).stamp(3)
    assert_equal E::Duration.days(1), T.plus_days(1) - T
    assert_equal T, T.plus_days(1) - E::Duration.days(1)
    assert_equal "-7.000d", (T - T.plus_weeks(1)).to_s
    assert_equal E::Duration.weeks(1), E::Duration.days(1) * 7
    assert_equal E::Duration.seconds(86_400), E::Duration.days(2) - E::Duration.days(1)
    assert_equal E::Duration.days(1), (-E::Duration.days(1)).abs
    assert_equal "2026@346.000", T.start_of_day.stamp(3)
    assert_equal 0, T.start_of_week.weekday
    assert_equal "2026@343", T.start_of_week.date
    assert_equal "2026@000", T.start_of_week_year.date
    assert_raises(ArgumentError) { T.plus_years(1, overflow: :wrap) }
  end

  def test_units
    assert_equal T, E::Instant.from_unix_ms(T.unix_ms)
    assert_equal T.unix_ns / 1_000_000_000, T.unix_seconds
    assert_equal(-1, E::Instant.from_unix_ns(-1).unix_seconds) # floor, not truncation
    assert_equal(-1, E::Instant.from_unix_ns(-1).unix_ms)
    assert_equal E::Instant.from_unix_ns(1_500_000_000), E::Instant.from_unix_seconds(1, 500_000_000)
    assert_equal E::Instant.from_unix_ns(2000), E::Instant.from_unix_us(2)
    assert_equal T.week + 1, T.iso_week
    assert_equal T.weekday + 1, T.iso_weekday
    assert_equal 371, T.year_length
  end

  def test_parse_duration_is_strict_and_uses_the_earliest_rule_on_the_magnitude
    assert_equal 5_400_000_000_000, E.parse_duration("0.0625d").ns
    assert_equal(-5_400_000_000_000, E.parse_duration("-62.5md").ns)
    # 0.000000000000001d names [0.0864, 0.1728) ns, which holds no nanosecond: toward zero, never -1
    assert_equal 0, E.parse_duration("0.000000000000001d").ns
    assert_equal 0, E.parse_duration("-0.000000000000001d").ns
    # 0.00000000000002d names [1.728, 2.592) ns: the smallest magnitude inside is 2, on both sides
    assert_equal 2, E.parse_duration("0.00000000000002d").ns
    assert_equal(-2, E.parse_duration("-0.00000000000002d").ns)
    assert_equal 1, E.parse_duration("0.00000000000001d").ns
    assert_equal(-1, E.parse_duration("-0.00000000000001d").ns)
    assert_equal 864_000_000, E.parse_duration("10\u00B5d").ns
    ["10\u03BCd", "1d\n", "\uFF11d", "1d".b + "\xFF".b, nil, 1, :"1d", 1.5].each do |bad|
      assert_raises(E::ParseError, bad.inspect) { E.parse_duration(bad) }
    end
    assert_raises(E::ParseError) { E.parse_duration("10\xB5d".dup.force_encoding("UTF-8")) } # invalid UTF-8
    assert_predicate E.parse_duration("1d"), :frozen?
  end

  def test_now_reads_the_clock_without_setting_it
    before = Time.now
    n = E.now
    assert_operator n.unix_ns, :>=, before.to_i * 1_000_000_000
    assert_operator (E.current - n).ns.abs, :<, 60_000_000_000
  end

  def test_pattern_matching_keys
    assert_equal({ week_year: 2026, day: 346 }, T.deconstruct_keys(nil).slice(:week_year, :day))
  end
  def test_spoken
    assert_equal "five thirty-four E M T", E.spoken(534)
    assert_equal "five thirty-four E M T", E.parse("2026@346.534").spoken
    assert_equal "zero hundred E M T", E.parse("2026@346").spoken
    assert_equal "nine ninety-nine E M T", E.parse("2026@346.9999").spoken # truncated, not rounded
    assert_equal "five oh five E M T", E.spoken(505)
    assert_equal "zero forty-one E M T", E.spoken(41)
    [-1, 1000].each { |n| assert_raises(RangeError) { E.spoken(n) } }
    [534.0, "534", nil].each { |n| assert_raises(TypeError) { E.spoken(n) } }
  end
end
