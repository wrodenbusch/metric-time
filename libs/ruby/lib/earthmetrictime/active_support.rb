# frozen_string_literal: true

# OPT-IN ActiveSupport / ActiveModel integration.
#
#   require "earthmetrictime/active_support"
#
#   Time.current.to_emt                  # ActiveSupport::TimeWithZone#to_emt (this file adds it)
#   EarthMetricTime.current              # uses Time.current, so travel_to / freeze_time apply
#   using EarthMetricTime::Refinements   # also refines TimeWithZone once this file is loaded
#
# and, when ActiveModel is loaded, the validator
#
#   validates :email, not_emt_stamp: true
#
# which rejects values shaped like an EMT stamp (SPEC section 4: a stamp is not an e-mail address,
# but URI::MailTo::EMAIL_REGEXP, the pattern Rails applications commonly validate with, accepts one).

require "active_support"
require "active_support/time"
require_relative "refinements"

module EarthMetricTime
  module ActiveSupportExt
    module TimeWithZone
      def to_emt
        EarthMetricTime::Instant.from_time(self)
      end
    end
  end

  module Refinements
    refine ::ActiveSupport::TimeWithZone do
      def to_emt
        EarthMetricTime::Instant.from_time(self)
      end
    end
  end

  class Instant
    # The instant as an ActiveSupport::TimeWithZone in Time.zone (UTC if none is set).
    def in_time_zone(zone = ::Time.zone || "UTC")
      to_time.in_time_zone(zone)
    end
  end

  class Duration
    # An ActiveSupport::Duration made only of fixed-length parts (seconds, minutes, hours, days,
    # weeks). Months and years have no fixed length and raise ArgumentError.
    # Truncated to the nanosecond.
    def self.from_active_support(duration)
      variable = duration.parts.keys & %i[months years]
      raise ArgumentError, "months and years have no fixed length in EMT" unless variable.empty?

      total = duration.parts.sum(0r) do |unit, n|
        n.to_r * ::ActiveSupport::Duration::PARTS_IN_SECONDS.fetch(unit)
      end
      new((total * 1_000_000_000).truncate)
    end

    # This duration as an ActiveSupport::Duration made of seconds only, exact to the nanosecond:
    # whole seconds are an Integer, anything else a Rational (never a Float), so
    # Duration.from_active_support(d.to_active_support) == d for every duration.
    def to_active_support
      whole, rem = @ns.abs.divmod(1_000_000_000)
      value = rem.zero? ? whole : Rational(@ns.abs, 1_000_000_000)
      ::ActiveSupport::Duration.seconds(@ns.negative? ? -value : value)
    end
  end
end

::ActiveSupport::TimeWithZone.include(EarthMetricTime::ActiveSupportExt::TimeWithZone)

if defined?(::ActiveModel::EachValidator)
  # Top-level so that `validates :attr, not_emt_stamp: true` resolves it.
  class NotEmtStampValidator < ::ActiveModel::EachValidator
    def validate_each(record, attribute, value)
      return unless EarthMetricTime.stamp_like?(value)

      record.errors.add(attribute, options[:message] || "is an Earth Metric Time stamp, not an e-mail address")
    end
  end
end
