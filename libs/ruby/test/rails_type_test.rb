# frozen_string_literal: true

require "test_helper"
require "open3"
require "rbconfig"

begin
  require "active_model"
  require "active_record"
  require "sqlite3"
  require "earthmetrictime/active_model_type"
  EMT_AR_AVAILABLE = true
rescue LoadError => e
  EMT_AR_AVAILABLE = false
  EMT_AR_ERROR = e.message
end

if EMT_AR_AVAILABLE
  ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
  ActiveRecord::Schema.verbose = false
  ActiveRecord::Schema.define do
    create_table :emt_events, force: true do |t|
      t.datetime :at, precision: 6
      t.string :at_stamp, limit: 40
      t.string :label
    end
  end

  class EmtEvent < ActiveRecord::Base
    self.table_name = "emt_events"
    attribute :at, :emt_instant
    attribute :at_stamp, :emt_instant, storage: :string
  end

  class EmtForm
    include ActiveModel::Model
    include ActiveModel::Attributes
    attribute :at, :emt_instant
  end
end

class RailsTypeTest < Minitest::Test
  E = EarthMetricTime

  def setup
    skip "activerecord/sqlite3 not installed: #{EMT_AR_ERROR}" unless EMT_AR_AVAILABLE
    EmtEvent.delete_all
  end

  def test_registered_in_both_registries
    assert_instance_of E::InstantType, ActiveModel::Type.lookup(:emt_instant)
    assert_instance_of E::InstantType, ActiveRecord::Type.lookup(:emt_instant)
    assert_equal :string, ActiveRecord::Type.lookup(:emt_instant, storage: :string).storage
    assert_equal :emt_instant, E::InstantType.new.type
    assert_raises(ArgumentError) { E::InstantType.new(storage: :float) }
  end

  def test_active_model_casting
    want = E.parse("2026@346.534")
    time = Time.at(1_796_906_937, 600_000_000, :nsec, in: "UTC")
    [want, "2026@346.534", "2026emt346.534", "mjd61384.534", time, time.getlocal("+05:45"), time.to_datetime].each do |input|
      form = EmtForm.new(at: input)
      assert_instance_of E::Instant, form.at, input.inspect
      assert_equal want, form.at, input.inspect
    end
    assert_equal E.parse("2026@346"), EmtForm.new(at: Date.new(2026, 12, 10)).at
    assert_nil EmtForm.new(at: nil).at
    # strings that are not EMT are not guessed at
    ["", "2026-12-10T12:48:57Z", "someone@example.com", "2025@364", "@346.534", " 2026@346.534"].each do |bad|
      assert_nil EmtForm.new(at: bad).at, bad.inspect
    end
    assert_nil EmtForm.new(at: Object.new).at
    # a bare number has no unit
    assert_raises(ArgumentError) { EmtForm.new(at: 1_796_906_937).at }
    assert_raises(ArgumentError) { EmtForm.new(at: 1.5).at }
  end

  def test_no_core_class_is_patched_by_the_type
    refute_respond_to Time.now, :to_emt unless defined?(EarthMetricTime::ActiveSupportExt)
    refute E::Instant.method_defined?(:year)
  end

  def test_time_storage_keeps_microseconds_floored_never_rounded
    ns = 1_796_906_937_600_000_999 # ...600000.999 microseconds: must not become ...600001
    rec = EmtEvent.create!(at: E::Instant.from_unix_ns(ns))
    raw = EmtEvent.connection.select_value("SELECT at FROM emt_events WHERE id = #{rec.id}")
    assert_equal "2026-12-10 12:48:57.600000", raw
    back = EmtEvent.find(rec.id).at
    assert_instance_of E::Instant, back
    assert_equal ns - 999, back.unix_ns
  end

  def test_string_storage_is_lossless_to_the_nanosecond
    ns = 1_796_906_937_600_000_999
    rec = EmtEvent.create!(at_stamp: E::Instant.from_unix_ns(ns))
    raw = EmtEvent.connection.select_value("SELECT at_stamp FROM emt_events WHERE id = #{rec.id}")
    assert_equal E::Instant.from_unix_ns(ns).stamp(18), raw
    assert_equal 27, raw.length
    assert_equal ns, EmtEvent.find(rec.id).at_stamp.unix_ns
  end

  # Every vector instant through both column types and back.
  def test_round_trip_on_every_vector_row
    rows = Vectors["instants"]
    assert_equal Vectors::EXPECTED_INSTANTS, rows.size
    instants = rows.map { |r| E::Instant.from_unix_ns(Integer(r["unix_ns"], 10)) }
    EmtEvent.transaction do
      instants.each_with_index { |t, i| EmtEvent.create!(id: i + 1, at: t, at_stamp: t) }
    end
    exact = 0
    seen = 0
    EmtEvent.order(:id).each do |rec|
      t = instants[rec.id - 1]
      seen += 1
      assert_equal t.unix_ns, rec.at_stamp.unix_ns, "string storage, row #{rec.id}"
      assert_equal t.unix_ns - t.unix_ns % 1000, rec.at.unix_ns, "time storage, row #{rec.id}"
      exact += 1 if rec.at == t
      assert_equal rows[rec.id - 1]["stamp5"], rec.at.stamp(5)
    end
    assert_equal Vectors::EXPECTED_INSTANTS, seen
    assert_equal 2769, exact # the rows that are whole microseconds
  end

  def test_queries_dirty_tracking_and_nil
    t = E.parse("2026@346.534")
    rec = EmtEvent.create!(at: t, at_stamp: t, label: "a")
    EmtEvent.create!(at: t + E::Duration.days(1), at_stamp: t + E::Duration.days(1), label: "b")
    assert_equal ["a"], EmtEvent.where(at: t).pluck(:label)
    assert_equal ["a"], EmtEvent.where(at_stamp: "2026@346.534").pluck(:label)
    assert_equal ["b"], EmtEvent.where("at > ?", t.to_time).pluck(:label)
    assert_equal %w[a b], EmtEvent.order(:at_stamp).pluck(:label) # 18-digit stamps sort as text
    assert_equal [t, t + E::Duration.days(1)], EmtEvent.order(:at).pluck(:at)

    rec = EmtEvent.find(rec.id)
    refute_predicate rec, :changed?
    rec.at = "2026@346.534"
    refute_predicate rec, :changed?, "assigning the same instant in another spelling is not a change"
    rec.at = "2026@346.535"
    assert_predicate rec, :at_changed?
    rec.update!(at: nil, at_stamp: nil)
    assert_nil EmtEvent.find(rec.id).at
    assert_nil EmtEvent.find(rec.id).at_stamp
  end

  def test_default_timezone_local_does_not_move_the_instant
    old = ActiveRecord.respond_to?(:default_timezone) ? ActiveRecord.default_timezone : ActiveRecord::Base.default_timezone
    old_tz = ENV["TZ"]
    ENV["TZ"] = "Asia/Kathmandu"
    set_default_timezone(:local)
    t = E.parse("2026@346.534")
    rec = EmtEvent.create!(at: t)
    assert_equal t, EmtEvent.find(rec.id).at
  ensure
    set_default_timezone(old) if old
    ENV["TZ"] = old_tz
  end

  # Boots a real (minimal) Rails application in a child process: the Railtie must register the
  # type in both registries and must not add to_emt to Time or TimeWithZone.
  def test_railtie_in_a_booted_rails_application
    begin
      require "rails/version"
    rescue LoadError
      skip "railties not installed"
    end
    script = File.expand_path("support/boot_rails_app.rb", __dir__)
    lib = File.expand_path("../lib", __dir__)
    out, err, status = Open3.capture3(RbConfig.ruby, "-I", lib, script)
    assert status.success?, "booting the Rails app failed:\n#{err}\n#{out}"
    lines = out.lines.map(&:chomp)
    assert_includes lines, "railtie=EarthMetricTime::Railtie"
    assert_includes lines, "not-loaded-before-boot"
    assert_includes lines, "active_model=EarthMetricTime::InstantType"
    assert_includes lines, "active_record=EarthMetricTime::InstantType"
    assert_includes lines, "roundtrip=2026@346.534"
    assert_includes lines, "time_patched=false"
    assert_includes lines, "twz_patched=false"
  end

  private

  def set_default_timezone(zone)
    if ActiveRecord.respond_to?(:default_timezone=)
      ActiveRecord.default_timezone = zone
    else
      ActiveRecord::Base.default_timezone = zone
    end
  end
end
