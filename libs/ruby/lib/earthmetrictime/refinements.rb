# frozen_string_literal: true

require "date"
require_relative "../earthmetrictime"

module EarthMetricTime
  # Scoped conversions. Nothing changes outside files that say
  #
  #   using EarthMetricTime::Refinements
  #
  # after which Time#to_emt, Date#to_emt and DateTime#to_emt exist in that file only.
  module Refinements
    refine ::Time do
      def to_emt
        EarthMetricTime::Instant.from_time(self)
      end
    end

    refine ::Date do
      def to_emt
        EarthMetricTime::Instant.from_date(self)
      end
    end

    refine ::DateTime do
      def to_emt
        EarthMetricTime::Instant.from_datetime(self)
      end
    end
  end
end
