# frozen_string_literal: true

require "test_helper"
require "date"
require "rbconfig"
require "open3"
require "earthmetrictime/refinements"

class AdaptersTest < Minitest::Test
  E = EarthMetricTime
  using EarthMetricTime::Refinements

  # Ruby's Time holds any integer nanosecond, so every vector row round-trips.
  def test_time_round_trip_on_every_vector_row
    n = 0
    Vectors["instants"].each do |r|
      ns = Integer(r["unix_ns"], 10)
      t = E::Instant.from_unix_ns(ns).to_time
      assert_predicate t, :utc?
      assert_equal ns, t.to_i * 1_000_000_000 + t.nsec
      assert_equal ns, E::Instant.from_time(t).unix_ns
      assert_equal ns, E.at(t).unix_ns
      assert_equal ns, t.to_emt.unix_ns
      n += 1
    end
    assert_equal Vectors::EXPECTED_INSTANTS, n
  end

  # Independent cross-check: Ruby's own ISO 8601 week-date fields (%G, %V, %u, computed by
  # strftime, not by this library) agree with week_year, week + 1, weekday + 1 on every row.
  def test_fields_agree_with_rubys_iso_week_date_on_every_vector_row
    n = 0
    Vectors["instants"].each do |r|
      t = Time.at(*Integer(r["unix_ns"], 10).divmod(1_000_000_000), :nsec).utc
      g, v, u = t.strftime("%G %V %u").split.map { |x| Integer(x, 10) }
      assert_equal [r["week_year"], r["week"] + 1, r["weekday"] + 1], [g, v, u], r["unix_ns"]
      d = E.at(t).to_date
      assert_equal [r["week_year"], r["week"] + 1, r["weekday"] + 1], [d.cwyear, d.cweek, d.cwday]
      assert_equal r["mjd_day"], d.mjd
      n += 1
    end
    assert_equal Vectors::EXPECTED_INSTANTS, n
  end

  def test_date_round_trip_on_every_vector_row
    n = 0
    Vectors["instants"].each do |r|
      ns = Integer(r["unix_ns"], 10)
      e = E::Instant.from_unix_ns(ns)
      d = e.to_date
      assert_instance_of Date, d
      assert_predicate d, :gregorian?
      back = E::Instant.from_date(d)
      assert_equal e.start_of_day, back
      assert_equal back, d.to_emt
      assert_equal back, E.at(d)
      # The calendar reform chosen for the Date object must not matter: same day number.
      assert_equal back, E::Instant.from_date(Date.jd(d.jd, Date::ITALY))
      n += 1
    end
    assert_equal Vectors::EXPECTED_INSTANTS, n
  end

  def test_datetime_round_trip_on_every_vector_row
    n = 0
    Vectors["instants"].each do |r|
      ns = Integer(r["unix_ns"], 10)
      e = E::Instant.from_unix_ns(ns)
      dt = e.to_datetime
      assert_instance_of DateTime, dt
      assert_equal 0, dt.offset
      assert_equal ns, E::Instant.from_datetime(dt).unix_ns
      assert_equal ns, dt.to_emt.unix_ns
      assert_equal ns, E.at(dt).unix_ns
      assert_equal ns, E::Instant.from_date(dt).unix_ns # a DateTime is never cut to its day
      assert_equal ns, E::Instant.from_datetime(dt.new_offset("+05:45")).unix_ns
      n += 1
    end
    assert_equal Vectors::EXPECTED_INSTANTS, n
  end

  def test_zone_never_matters
    utc = Time.utc(2026, 12, 10, 12, 48, 57, Rational(600_000_000, 1000))
    assert_equal "2026@346.534", utc.to_emt.stamp(3)
    assert_equal utc.to_emt, utc.getlocal("-06:00").to_emt
    assert_equal utc.to_emt, Time.new(2026, 12, 10, 21, 48, Rational(576, 10), "+09:00").to_emt
    # Late evening in Chicago on 31 Dec is already the next UTC day.
    assert_equal "2026@368", Time.new(2026, 12, 31, 18, 0, 0, "-06:00").to_emt.date
  end

  def test_sub_nanosecond_time_is_truncated_not_rounded
    t = Time.at(Rational(-1, 3_000_000_000)).utc # a third of a nanosecond before the epoch
    assert_equal(-1, E::Instant.from_time(t).unix_ns)
    dt = DateTime.jd(2_440_588, 0, 0, Rational(2_999_999_999, 3_000_000_000), 0, Date::GREGORIAN)
    assert_equal 999_999_999, E::Instant.from_datetime(dt).unix_ns
  end

  def test_type_errors
    assert_raises(TypeError) { E::Instant.from_time("2026-12-13") }
    assert_raises(TypeError) { E::Instant.from_date(Time.now) }
    assert_raises(TypeError) { E::Instant.from_datetime(Date.today) }
    assert_raises(TypeError) { E.at("2026@346") }
  end

  def ruby(code)
    out, status = Open3.capture2e(RbConfig.ruby, "-I", File.expand_path("../lib", __dir__), "-e", code)
    assert status.success?, out
    out.strip
  end

  def test_no_monkey_patching_by_default
    out = ruby(<<~'RUBY')
      require "date"
      require "earthmetrictime"
      require "earthmetrictime/refinements"
      print [Time.now, Date.today, DateTime.now, 1, "x"].map { |o| o.respond_to?(:to_emt) }.uniq.inspect
    RUBY
    assert_equal "[false]", out
  end

  def test_core_ext_is_opt_in_and_works
    out = ruby(<<~'RUBY')
      require "earthmetrictime/core_ext"
      t = Time.utc(2026, 12, 10, 12, 48, 57.6r)
      print [t.to_emt.stamp(3), Date.new(2027, 1, 1).to_emt.date, t.to_datetime.to_emt.stamp(3),
             1.respond_to?(:to_emt), Time.now.respond_to?(:year) && !t.to_emt.respond_to?(:year)].join(" ")
    RUBY
    assert_equal "2026@346.534 2026@368 2026@346.534 false true", out
  end
end
