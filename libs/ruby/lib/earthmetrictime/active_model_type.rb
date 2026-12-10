# frozen_string_literal: true

# OPT-IN attribute type for ActiveModel and ActiveRecord.
#
#   require "earthmetrictime/active_model_type"     # done for you inside a Rails app (see railtie.rb)
#
#   class Event < ApplicationRecord
#     attribute :happened_at, :emt_instant                    # datetime / timestamptz column
#     attribute :happened_stamp, :emt_instant, storage: :string   # string / text column
#   end
#
#   event.happened_at = "2026@346.534"      # or a Time, Date, TimeWithZone, Instant
#   event.happened_at                       # => #<EarthMetricTime::Instant 2026@346.53400 ...>
#   Event.where(happened_at: EarthMetricTime.parse("2026@346.534"))
#
# Two storages:
#
#   storage: :time    (default) The database holds an ordinary UTC timestamp; the stamp is only a
#                     way of reading it. Precision is the column's: at most microseconds on SQLite,
#                     PostgreSQL and MySQL, so an Instant is FLOORED to the microsecond on write.
#   storage: :string  The database holds the 18-digit stamp ("2026@346.534000000000000000"), which
#                     is lossless to the nanosecond (SPEC section 3) and, for week-years 0000-9999,
#                     sorts as text in time order. Needs a column of at least 27 characters.
#
# Loading this file registers the type :emt_instant and does nothing else: it adds no method to
# Time or any other class.

require "active_model"
require_relative "../earthmetrictime"

module EarthMetricTime
  class InstantType < ::ActiveModel::Type::Value
    STORAGES = %i[time string].freeze
    STRING_DIGITS = 18

    attr_reader :storage

    # precision/limit/scale are accepted because schema-derived options may be passed along.
    def initialize(storage: :time, precision: nil, limit: nil, scale: nil)
      storage = storage.to_sym
      raise ArgumentError, "storage must be :time or :string, got #{storage.inspect}" unless STORAGES.include?(storage)

      @storage = storage
      super(precision: precision, limit: limit, scale: scale)
    end

    def type
      :emt_instant
    end

    # Instant -> what the database driver receives.
    def serialize(value)
      instant = cast(value)
      return nil if instant.nil?

      if storage == :string
        instant.stamp(STRING_DIGITS)
      else
        # Floor to the microsecond here, explicitly: database timestamps hold no more, and the
        # instant must never be rounded up into the next reading.
        time_type.serialize(Instant.from_unix_ns(instant.unix_ns - instant.unix_ns % 1000).to_time)
      end
    end

    # Raw database value -> Instant.
    def deserialize(value)
      return nil if value.nil?
      return value if value.is_a?(Instant)

      if storage == :string
        value.is_a?(::String) ? parse_or_nil(value) : cast(value)
      else
        time = time_type.deserialize(value)
        time.nil? ? nil : Instant.from_time(time)
      end
    end

    def ==(other)
      other.is_a?(InstantType) && storage == other.storage && super
    end
    alias eql? ==

    def hash
      [self.class, storage, precision, limit, scale].hash
    end

    private

    # User input -> Instant. Strings must be EMT (stamp, restricted form or day count) and are
    # parsed strictly; a string that is not EMT becomes nil, as Rails does for an unparseable
    # date. Bare numbers are refused: their unit would be a guess.
    def cast_value(value)
      case value
      when Instant then value
      when ::String then parse_or_nil(value)
      when ::Numeric
        raise ArgumentError, "a bare number is ambiguous: use EarthMetricTime::Instant.from_unix_ns / " \
                             "from_unix_ms / from_unix_seconds"
      else
        begin
          EarthMetricTime.at(value)
        rescue TypeError
          nil
        end
      end
    end

    def parse_or_nil(string)
      EarthMetricTime.parse(string)
    rescue ParseError
      nil
    end

    # Rails' own datetime type does the reading and writing of timestamps (it knows the
    # configured default_timezone and the driver's string format); precision 6 = microseconds.
    def time_type
      @time_type ||= if defined?(::ActiveRecord::Type::DateTime)
                       ::ActiveRecord::Type::DateTime.new(precision: 6)
                     else
                       ::ActiveModel::Type::DateTime.new(precision: 6)
                     end
    end
  end

  # Idempotent. ActiveRecord keeps its own registry, filled when (and if) ActiveRecord loads.
  def self.register_active_model_type!
    ::ActiveModel::Type.register(:emt_instant, InstantType)
    ::ActiveSupport.on_load(:active_record) do
      ::ActiveRecord::Type.register(:emt_instant, EarthMetricTime::InstantType)
    end
    true
  end
end

EarthMetricTime.register_active_model_type!
