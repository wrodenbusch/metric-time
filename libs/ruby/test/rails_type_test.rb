# frozen_string_literal: true

require "test_helper"
require "open3"
require "rbconfig"

# The database: in-memory SQLite by default; a real server when EMT_DATABASE_URL is set, e.g.
#   postgresql://postgres:secret@host/emt_test     mysql2://root:secret@host/emt_test
# (test/run-db.sh starts throwaway PostgreSQL and MySQL containers and runs this file on each).
EMT_DB_URL = ENV["EMT_DATABASE_URL"]
EMT_DB = case EMT_DB_URL
         when nil, "" then :sqlite
         when /\Apostgres/ then :postgresql
         when /\A(mysql2|trilogy)/ then :mysql
         else raise "unsupported EMT_DATABASE_URL"
         end

begin
  require "active_model"
  require "active_record"
  require({ sqlite: "sqlite3", postgresql: "pg", mysql: "mysql2" }.fetch(EMT_DB))
  require "earthmetrictime/active_model_type"
  EMT_AR_AVAILABLE = true
rescue LoadError => e
  EMT_AR_AVAILABLE = false
  EMT_AR_ERROR = e.message
end

# pinned by test/run-db.sh, which knows which server it started
EMT_MYSQL_NATIVE = Integer(ENV.fetch("EMT_MYSQL_NATIVE", "-1"))
EMT_MYSQL_EXACT = Integer(ENV.fetch("EMT_MYSQL_EXACT", "-1"))

if EMT_AR_AVAILABLE
  if EMT_DB == :sqlite
    ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
  else
    ActiveRecord::Base.establish_connection(EMT_DB_URL)
  end
  ActiveRecord::Schema.verbose = false
  ActiveRecord::Schema.define do
    create_table :emt_events, force: true do |t|
      # the native instant column of each server: timestamptz(6) on PostgreSQL, datetime(6) elsewhere
      if EMT_DB == :postgresql
        t.timestamptz :at, precision: 6
      else
        t.datetime :at, precision: 6
      end
      t.string :at_stamp, limit: 40
      t.string :label
    end
  end

  class EmtEvent < ActiveRecord::Base
    self.table_name = "emt_events"
    attribute :at, :emt_instant
    attribute :at_stamp, :emt_instant, storage: :string
  end

  # the same table through plain Rails, with no :emt_instant attribute
  class EmtPlainEvent < ActiveRecord::Base
    self.table_name = "emt_events"
  end

  class EmtForm
    include ActiveModel::Model
    include ActiveModel::Attributes
    attribute :at, :emt_instant
  end
end

class RailsTypeTest < Minitest::Test
  E = EarthMetricTime

  # What the native column can hold, as [first unix_ns, one past the last unix_ns], and how many
  # of the 6576 vector instants fall inside. Outside it only string storage works.
  #   SQLite      stores text: everything.
  #   PostgreSQL  timestamptz: 4713 BC to 294276 AD; 4 vector rows are earlier.
  #   MySQL       datetime(6): tested from 0001-01-01 (MySQL documents 1000-01-01 as the start of
  #               the supported range; years 1-999 are stored and read back correctly here) up to,
  #               but not including, the last second of 9999: for 9999-12-31 23:59:59.x the mysql2
  #               driver falls back to a DateTime and returns the value WITHOUT its microseconds.
  NATIVE_RANGE = {
    sqlite: [nil, nil, 6576],
    postgresql: [-210_866_803_200_000_000_000, nil, 6572],
    mysql: [-62_135_596_800_000_000_000, 253_402_300_799_000_000_000, EMT_MYSQL_NATIVE]
  }.fetch(EMT_DB)

  # The stored value as the server itself prints it, in UTC with six fraction digits.
  RAW_AT_SQL = {
    sqlite: "at",
    postgresql: "to_char(at AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI:SS.US')",
    mysql: "DATE_FORMAT(at, '%Y-%m-%d %H:%i:%s.%f')"
  }.fetch(EMT_DB)

  def native?(instant)
    lo, hi, = NATIVE_RANGE
    (lo.nil? || instant.unix_ns >= lo) && (hi.nil? || instant.unix_ns < hi)
  end

  def test_the_column_types_are_what_this_run_claims
    at = EmtEvent.columns_hash.fetch("at")
    # PostgreSQL reports timestamptz(6) without the (6): six is that type's default and maximum
    expected = { sqlite: /datetime/i, postgresql: /\Atimestamp with time zone\z/i, mysql: /datetime\(6\)/i }.fetch(EMT_DB)
    assert_match expected, at.sql_type
    assert_equal 6, at.precision unless EMT_DB == :postgresql
    assert_equal EMT_DB.to_s, EmtEvent.connection.adapter_name.downcase.sub("mysql2", "mysql").sub("trilogy", "mysql")
  end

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
    raw = EmtEvent.connection.select_value("SELECT #{RAW_AT_SQL} FROM emt_events WHERE id = #{rec.id}")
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
      # the string column takes every row; the native column only what the server's type can hold
      instants.each_with_index { |t, i| EmtEvent.create!(id: i + 1, at: (native?(t) ? t : nil), at_stamp: t) }
    end
    exact = 0
    seen = 0
    native = 0
    EmtEvent.order(:id).each do |rec|
      t = instants[rec.id - 1]
      seen += 1
      assert_equal t.unix_ns, rec.at_stamp.unix_ns, "string storage, row #{rec.id}"
      next assert_nil(rec.at) unless native?(t)

      native += 1
      refute_nil rec.at, "time storage read back nil, row #{rec.id} (#{rows[rec.id - 1]['stamp5']})"
      assert_equal t.unix_ns - t.unix_ns % 1000, rec.at.unix_ns, "time storage, row #{rec.id}"
      exact += 1 if rec.at == t
      assert_equal rows[rec.id - 1]["stamp5"], rec.at.stamp(5)
    end
    assert_equal Vectors::EXPECTED_INSTANTS, seen
    assert_equal NATIVE_RANGE[2], native
    # the rows that are whole microseconds (all 2769 of them lie inside PostgreSQL's range)
    assert_equal({ sqlite: 2769, postgresql: 2769, mysql: EMT_MYSQL_EXACT }.fetch(EMT_DB), exact)
    # the server agrees about the instant itself, not only Rails reading back what it wrote
    return if EMT_DB == :sqlite

    sample = instants.each_with_index.select { |t, _| native?(t) }.each_slice(97).map(&:first)
    sample.each do |t, i|
      raw = EmtEvent.connection.select_value("SELECT #{RAW_AT_SQL} FROM emt_events WHERE id = #{i + 1}")
      next unless t.week_year.between?(1000, 9998) # plain four-digit years, comparable as text

      floored = t.unix_ns - t.unix_ns % 1000
      assert_equal Time.at(floored / 1_000_000_000, floored % 1_000_000_000, :nsec, in: "UTC").strftime("%Y-%m-%d %H:%M:%S.%6N"), raw
    end
  end

  # The native column rejects (or cannot represent) what lies outside its range; say so loudly
  # rather than storing something else.
  # (not defined for SQLite, which stores text and has no range)
  def test_instants_outside_the_native_range_do_not_store_silently
    early = E::Instant.from_unix_ns(NATIVE_RANGE[0] - 86_400_000_000_000 * 400)
    refute native?(early)
    stored = begin
      rec = EmtEvent.create!(at: early)
      EmtEvent.find(rec.id).at
    rescue ActiveRecord::StatementInvalid, ActiveRecord::RangeError, ArgumentError, RangeError
      :raised
    end
    refute_equal early, stored, "an out-of-range instant must not appear to round-trip" unless stored == :raised
    @out_of_range_behaviour = stored
    puts "\n[#{EMT_DB}] an instant before the native range: #{stored == :raised ? 'the INSERT raises' : "stored as #{stored.inspect}"}"
    assert_equal early, EmtEvent.find(EmtEvent.create!(at_stamp: early).id).at_stamp
    return unless EMT_DB == :mysql

    # the last second of year 9999 through the mysql2 driver: reported, not asserted, because it
    # is the driver's behaviour and may change
    last = E::Instant.from_unix_ns(253_402_300_799_999_999_000)
    back = EmtEvent.find(EmtEvent.create!(at: last).id).at
    raw = EmtEvent.connection.select_value("SELECT MAX(#{RAW_AT_SQL}) FROM emt_events")
    puts "[mysql] 9999-12-31 23:59:59.999999: the server holds #{raw}; read back as #{back.stamp(11)} " \
         "(#{back == last ? 'exact' : 'microseconds lost in the driver'})"
  end
  remove_method :test_instants_outside_the_native_range_do_not_store_silently if EMT_DB == :sqlite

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

  # default_timezone = :local makes Rails write wall-clock times in the Ruby process's zone.
  # The type must then do exactly what Rails' own datetime attribute does with the same column:
  # on SQLite and MySQL (zone-less columns) the instant survives; on a PostgreSQL timestamptz
  # column Rails requires the process zone to equal the session zone, and when it does not, every
  # datetime attribute shifts, with or without this gem.
  def test_default_timezone_local_behaves_exactly_like_a_plain_rails_datetime
    old = ActiveRecord.respond_to?(:default_timezone) ? ActiveRecord.default_timezone : ActiveRecord::Base.default_timezone
    old_tz = ENV["TZ"]
    ENV["TZ"] = "Asia/Kathmandu"
    set_default_timezone(:local)
    t = E.parse("2026@346.534")
    rec = EmtEvent.create!(at: t)
    plain = EmtPlainEvent.create!(at: t.to_time)
    ours = EmtEvent.find(rec.id).at
    rails = EmtPlainEvent.find(plain.id).at
    assert_equal E.at(rails), ours, "same value as a plain Rails datetime attribute given the same instant"
    assert_equal E.at(EmtPlainEvent.find(rec.id).at), E.at(EmtEvent.find(plain.id).at.to_time), "and the same stored value"
    if EMT_DB == :postgresql
      puts "\n[postgresql] default_timezone=:local with TZ=Asia/Kathmandu against a UTC session: " \
           "Rails stores #{E.at(rails).stamp(3)} for 2026@346.534 (plain attribute and :emt_instant alike)"
    else
      assert_equal t, ours
    end
    # with the process zone equal to the session zone nothing moves, on every server
    ENV["TZ"] = "UTC"
    assert_equal t, EmtEvent.find(EmtEvent.create!(at: t).id).at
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
    assert_includes out.lines.map(&:chomp), "adapter=#{EmtEvent.connection.adapter_name}" if status.success?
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
