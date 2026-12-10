# frozen_string_literal: true

require "test_helper"
require "uri"

begin
  require "active_model"
  require "earthmetrictime/active_support"
  require "active_support/testing/time_helpers"
  EMT_RAILS_AVAILABLE = true
rescue LoadError => e
  EMT_RAILS_AVAILABLE = false
  EMT_RAILS_ERROR = e.message
end

class ActiveSupportTest < Minitest::Test
  E = EarthMetricTime
  using EarthMetricTime::Refinements if EMT_RAILS_AVAILABLE
  include ActiveSupport::Testing::TimeHelpers if EMT_RAILS_AVAILABLE

  def setup
    skip "activesupport/activemodel not installed: #{EMT_RAILS_ERROR}" unless EMT_RAILS_AVAILABLE
    @old_zone = Time.zone
  end

  def teardown
    Time.zone = @old_zone if EMT_RAILS_AVAILABLE
  end

  def test_time_with_zone_to_emt_ignores_the_zone
    utc = Time.utc(2026, 12, 10, 12, 48, 57, 600_000)
    %w[UTC Asia/Kathmandu America/Chicago Pacific/Kiritimati].each do |zone|
      twz = utc.in_time_zone(zone)
      assert_instance_of ActiveSupport::TimeWithZone, twz
      assert_equal "2026@346.534", twz.to_emt.stamp(3)
      assert_equal E::Instant.from_time(utc), twz.to_emt
      assert_equal twz.to_emt, E.at(twz)
    end
  end

  def test_time_with_zone_round_trip_on_every_vector_row
    Time.zone = "Asia/Kathmandu"
    n = 0
    Vectors["instants"].each do |r|
      ns = Integer(r["unix_ns"], 10)
      e = E::Instant.from_unix_ns(ns)
      twz = e.in_time_zone
      assert_instance_of ActiveSupport::TimeWithZone, twz
      assert_equal ns, twz.to_emt.unix_ns
      n += 1
    end
    assert_equal Vectors::EXPECTED_INSTANTS, n
  end

  def test_current_follows_time_current_and_time_travel
    Time.zone = "America/Chicago"
    travel_to Time.utc(2027, 1, 1, 0, 0, 0) do
      assert_equal "2026@368.000", E.current.stamp(3)
      assert_equal "2026@368.000", Time.current.to_emt.stamp(3)
      assert_equal Time.current.to_emt, Time.zone.now.to_emt
    end
  end

  def test_active_support_durations
    assert_equal E::Duration.days(1), E::Duration.from_active_support(1.day)
    assert_equal "62.5md", E::Duration.from_active_support(90.minutes).format(:md, 1)
    assert_equal E::Duration.weeks(2) + E::Duration.seconds(3), E::Duration.from_active_support(2.weeks + 3.seconds)
    assert_equal E::Duration.new(500_000_000), E::Duration.from_active_support(0.5.seconds)
    assert_raises(ArgumentError) { E::Duration.from_active_support(1.month) }
    assert_raises(ArgumentError) { E::Duration.from_active_support(1.year) }
  end

  def test_to_active_support_duration_is_exact_and_inverts
    assert_equal 90.minutes, E.parse_duration("62.5md").to_active_support
    assert_equal 1.day, E::Duration.days(1).to_active_support
    assert_equal(-36.hours, E.parse_duration("-1.5d").to_active_support)
    asd = E::Duration.new(1_500_000_001).to_active_support
    assert_instance_of ActiveSupport::Duration, asd
    assert_equal Rational(1_500_000_001, 1_000_000_000), asd.value
    refute_kind_of Float, asd.value
    assert_kind_of Integer, E::Duration.seconds(5).to_active_support.value
    assert_equal [:seconds], asd.parts.keys
    # every duration in the vectors survives the round trip to the nanosecond
    rows = Vectors["duration_roundtrip"]
    assert_equal 200, rows.size
    rows.each do |r|
      d = E::Duration.new(Integer(r["ns"], 10))
      assert_equal d, E::Duration.from_active_support(d.to_active_support), r["ns"]
    end
    Vectors["duration_ok"].each do |c|
      d = E.parse_duration(c["input"])
      assert_equal d, E::Duration.from_active_support(d.to_active_support), c["input"]
    end
    t = Time.utc(2026, 12, 10)
    assert_equal Time.utc(2026, 12, 10, 12), t + E.parse_duration("500md").to_active_support
  end

  if EMT_RAILS_AVAILABLE
    class Unguarded
      include ActiveModel::Model
      attr_accessor :email

      validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }
    end

    class Guarded < Unguarded
      validates :email, not_emt_stamp: true
    end
  end

  # ActiveModel ships no e-mail validator; applications use `format:` with a pattern, most often
  # URI::MailTo::EMAIL_REGEXP. That ACCEPTS a stamp (recorded here), and not_emt_stamp fixes it.
  def test_rails_format_validation_accepts_stamps_and_the_guard_rejects_them
    ["2026@346.534", "2026@046.534", "2026@100.5"].each do |s|
      assert Unguarded.new(email: s).valid?, "plain format validation is expected to accept #{s}"
      refute Guarded.new(email: s).valid?, s
    end
    assert Guarded.new(email: "user@example.com").valid?
  end
end
