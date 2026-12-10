# frozen_string_literal: true

require_relative "earthmetrictime/version"
require_relative "earthmetrictime/calendar"
require_relative "earthmetrictime/format"
require_relative "earthmetrictime/duration"
require_relative "earthmetrictime/instant"

# Earth Metric Time: one decimal clock and calendar for the whole Earth.
#
#   EarthMetricTime.parse("2026@346.534").to_time  # => 2026-12-10 12:48:57.6 UTC
#   EarthMetricTime.at(Time.now).stamp(3)          # => "2026@346.534"
#
# Requiring this file adds nothing to Time, Date or any other core class.
# See earthmetrictime/refinements (scoped) and earthmetrictime/core_ext (global, opt-in).
module EarthMetricTime
  module_function

  # Reads (never sets) the system clock.
  def now
    Instant.now
  end

  # Under ActiveSupport this is Time.current (so Rails time-travel test helpers apply);
  # otherwise the same as .now. The configured zone never affects the result.
  def current
    ::Time.respond_to?(:current) ? Instant.from_time(::Time.current) : Instant.now
  end

  # Instant from a Time, Date, DateTime, ActiveSupport::TimeWithZone or another Instant.
  def at(value)
    case value
    when Instant then value
    else
      if defined?(::Date) && value.is_a?(::Date)
        Instant.from_date(value) # dispatches DateTime too
      elsif value.respond_to?(:to_i) && value.respond_to?(:nsec)
        Instant.from_time(value)
      else
        raise TypeError, "cannot convert #{value.class} to an EarthMetricTime::Instant " \
                         "(integers are ambiguous: use Instant.from_unix_ns / from_unix_ms / from_unix_seconds)"
      end
    end
  end

  def parse(string)
    Instant.parse(string)
  end

  def parse_url(string)
    Instant.parse_url(string)
  end

  # "534emt", "534.12emt", "534 EMT" -> integer nanoseconds of the day.
  # A time alone is not an instant, so this returns a number, not an Instant.
  def parse_time(string)
    Format.parse_time(string)
  end

  # "0.0625d", "62.5md", "10ud", "-1.5d" -> EarthMetricTime::Duration (strict; the smallest
  # magnitude inside the written interval, so parse_duration(s).format(unit, p) == s).
  def parse_duration(string)
    Duration.parse(string)
  end

  # English spoken form of whole millidays 0..999: spoken(534) -> "five thirty-four E M T".
  # Raises RangeError outside 0..999 and TypeError for a non-Integer.
  def spoken(millidays)
    Format.spoken(millidays)
  end

  # Integer nanoseconds of the day -> "534emt".
  def format_time(ns_of_day, precision = 3)
    Calendar.int!(ns_of_day, "ns_of_day")
    raise RangeError, "time of day out of range" unless ns_of_day >= 0 && ns_of_day < NS_PER_DAY

    Format.time(ns_of_day, precision)
  end

  def year_start(week_year)
    Calendar.year_start(week_year)
  end

  def year_length(week_year)
    Calendar.year_length(week_year)
  end

  def long_year?(week_year)
    Calendar.long_year?(week_year)
  end

  # SPEC section 4 guard. True for anything shaped like a stamp ("2026@346.534"), whether or not
  # the day exists. A stamp also has the shape of an e-mail address, and URI::MailTo::EMAIL_REGEXP
  # accepts it; call this before e-mail validation, auto-linking or @-mention detection.
  def stamp_like?(string)
    string.is_a?(String) && string.valid_encoding? && Format::STAMP_LIKE.match?(string)
  end
end

# Inside a Rails application only: register the :emt_instant attribute type (see railtie.rb).
require_relative "earthmetrictime/railtie" if defined?(::Rails::Railtie)
