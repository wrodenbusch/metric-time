# frozen_string_literal: true

# OPT-IN. Requiring this file adds #to_emt to Time, Date and DateTime globally
# (and to ActiveSupport::TimeWithZone when ActiveSupport is already loaded).
# Plain `require "earthmetrictime"` never does this.

require "date"
require_relative "../earthmetrictime"

module EarthMetricTime
  module CoreExt
    module Time
      def to_emt
        EarthMetricTime::Instant.from_time(self)
      end
    end

    module Date
      def to_emt
        EarthMetricTime::Instant.from_date(self) # dispatches DateTime too
      end
    end
  end
end

::Time.include(EarthMetricTime::CoreExt::Time)
::Date.include(EarthMetricTime::CoreExt::Date)
if defined?(::ActiveSupport::TimeWithZone)
  ::ActiveSupport::TimeWithZone.include(EarthMetricTime::CoreExt::Time)
end
