# earthmetrictime (Ruby)

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This gem converts
between Ruby's `Time`, `Date`, `DateTime` (and ActiveSupport's `TimeWithZone`) and EMT, in pure
integer arithmetic with no dependencies. Specification: <https://earthmetrictime.com>.

## Install

```ruby
# Gemfile
gem "earthmetrictime"
```

Ruby 2.7 or later. Not yet published to rubygems.org; until it is, point the Gemfile at a checkout
(`gem "earthmetrictime", path: "libs/ruby"`).

## Example

```ruby
require "earthmetrictime"

t = EarthMetricTime.at(Time.utc(2026, 12, 10, 12, 48, 57.6r))
t.stamp(3)                                    # => "2026@346.534"
t.time                                        # => "534emt"
[t.week_year, t.day, t.weekday, t.week]       # => [2026, 346, 3, 49]
EarthMetricTime.parse("2026@346.534").to_time # => 2026-12-10 12:48:57.6 UTC
```

## The year is `week_year`, never `year`

The year number in an EMT date is the ISO 8601 week-numbering year. It is **not** the Gregorian
year on a few days around most New Years: 1 January 2027 is `2026@368`. So there is no `#year`
anywhere in this gem (`Instant#respond_to?(:year)` is false) and you must never build an EMT date
by copying `Time#year`, or a `Time` by copying `week_year`. Convert through the instant:
`EarthMetricTime.at(time)` and `instant.to_time`. Days, weeks, weekdays (0 = Monday) and quarters
count from 0.

## Adapters

Every conversion goes through the instant (integer nanoseconds since the Unix epoch). Time zones
never affect the result: EMT has one clock for the whole Earth.

| Ruby type | To EMT | From EMT | Notes |
|---|---|---|---|
| `Time` | `EarthMetricTime.at(t)`, `Instant.from_time(t)` | `instant.to_time` | Returns a UTC `Time`. Full nanosecond precision; sub-nanosecond `Time`s are truncated. |
| `Date` | `EarthMetricTime.at(d)`, `Instant.from_date(d)` | `instant.to_date` | A `Date` means that **UTC day**; the instant is its first nanosecond. `to_date` drops the time of day. |
| `DateTime` | `EarthMetricTime.at(dt)`, `Instant.from_datetime(dt)` | `instant.to_datetime` | Offset is normalised to UTC; returns offset 0. |
| `ActiveSupport::TimeWithZone` | `EarthMetricTime.at(twz)`, `twz.to_emt`¹ | `instant.in_time_zone`¹ | ¹ after `require "earthmetrictime/active_support"`. |
| ActiveModel / ActiveRecord attribute | `attribute :at, :emt_instant`² | reads back an `Instant` | ² registered automatically in a Rails app; see "Rails" below. |
| `ActiveSupport::Duration` | `Duration.from_active_support(90.minutes)`¹ | `duration.to_active_support`¹ | Exact to the nanosecond both ways (seconds as an Integer or Rational, never a Float). Months and years are refused: they have no fixed length. |
| Unix time | `Instant.from_unix_ns`, `from_unix_us`, `from_unix_ms`, `from_unix_seconds(s, ns = 0)` | `unix_ns`, `unix_ms`, `unix_seconds` | Integers only. A `Float` raises `TypeError`. |
| MJD | `Instant.from_mjd_day(day, ns_of_day = 0)`, `parse("mjd61384.534")` | `mjd_day`, `mjd(precision)` | |
| The clock | `EarthMetricTime.now`, `EarthMetricTime.current` | – | `current` uses `Time.current` under ActiveSupport, so `travel_to` applies. Never sets the clock. |

### `to_emt`, three ways

Requiring `earthmetrictime` adds nothing to any core class. Choose one:

```ruby
# 1. Explicit (always available)
EarthMetricTime.at(Time.now)

# 2. Refinements: #to_emt exists only in files that ask for it
require "earthmetrictime/refinements"
using EarthMetricTime::Refinements
Time.now.to_emt; Date.today.to_emt; DateTime.now.to_emt

# 3. Opt-in global core extension
require "earthmetrictime/core_ext"
Time.now.to_emt

# ActiveSupport (opt-in; adds TimeWithZone#to_emt globally). The Railtie does NOT load this.
require "earthmetrictime/active_support"
Time.current.to_emt.stamp(3)
EarthMetricTime.current
```

## Written forms

```ruby
t.stamp          # "2026@346.53412"   canonical; precision 0..18, default 5
t.date           # "2026@346"
t.time           # "534emt"           t.time(5) => "534.12emt"
t.clock          # ".534"             displays only
t.short          # "@346.534"         displays only; never stored or parsed
t.mjd            # "mjd61384.53412"
t.restricted     # "2026emt346.53412" the only fallback where "@" is forbidden
t.url            # "2026%40346.53412" for a URL path or query

EarthMetricTime.parse("2026emt346.534")       # stamp, restricted or mjd -> Instant
EarthMetricTime.parse_url("2026%40346.534")   # also accepts %40
EarthMetricTime.parse_time("534.12emt")       # -> integer ns of day (not an instant)
```

Fractions are truncated, never rounded. Parsing is strict and raises `EarthMetricTime::ParseError`
(an `ArgumentError`). A written value names an interval of `10^-p` day and parsing returns the
**earliest nanosecond inside it**, so `parse(s).stamp(p) == s` and `parse(t.stamp(p)) <= t`.
With **14 or more fraction digits a stamp carries the nanosecond exactly**
(`parse(t.stamp(14)) == t`); with fewer it is a reading, not a lossless encoding. To serialise
without loss write `t.stamp(14)` (18 is the maximum), or store `t.unix_ns` / a `Time` and carry
the stamp beside it.

## Arithmetic and durations

```ruby
t.plus_days(1); t.plus_weeks(2); t.plus_millidays(62); t.plus_ns(1)
t.plus_years(1)                       # same day number; leap-week days clamp to day 363
t.plus_years(1, overflow: :raise)     # ... or raise RangeError instead
t + EarthMetricTime::Duration.millidays(62)
(t2 - t).format(:md, 1)               # "62.5md"; units :d, :md, :ud
EarthMetricTime.parse_duration("62.5md")       # => Duration of 5_400_000_000_000 ns
EarthMetricTime::Duration.parse("-1.5d").ns    # => -129_600_000_000_000
```

There is no year-length duration. `parse_duration` reads `-?DIGITS[.DIGITS](d|md|ud|µd)` strictly
(no whitespace, no `+`, no leading zeros, at most 18 fraction digits); formatting writes `ud`,
never `µd`. Parsing follows the same rule as for instants, applied to the magnitude: the smallest
magnitude inside the written interval, else truncated toward zero. So
`parse_duration(s).format(unit, p) == s`, and **14 or more fraction digits of a day carry a
nanosecond duration exactly** (`d.format(:d, 14)`, `d.format(:md, 11)`, `d.format(:ud, 8)`).

## Spoken form

```ruby
EarthMetricTime.spoken(534)     # => "five thirty-four E M T"
t.spoken                        # the instant's whole millidays, truncated
```

English only: the first digit as a word, then the last two as a number (`500` "five hundred",
`505` "five oh five", `041` "zero forty-one"). `spoken` raises `RangeError` outside 0..999.

## Rails

In a Rails application the gem's Railtie registers one attribute type, `:emt_instant`, and does
nothing else (no core extensions; outside Rails, `require "earthmetrictime/active_model_type"`).

```ruby
class Event < ApplicationRecord
  attribute :happened_at, :emt_instant                        # datetime / timestamptz column
  attribute :happened_stamp, :emt_instant, storage: :string   # string column, 27+ characters
end

event.happened_at = "2026@346.534"     # or a Time, Date, TimeWithZone, Instant
event.happened_at.stamp(3)             # => "2026@346.534"
Event.where(happened_at: EarthMetricTime.parse("2026@346.534"))
```

| `storage:` | Column holds | Precision that survives |
|---|---|---|
| `:time` (default) | an ordinary UTC timestamp | the column's, at most microseconds: the instant is **floored** to the microsecond on write |
| `:string` | the 18-digit stamp, `2026@346.534000000000000000` | every nanosecond; sorts as text for week-years 0000–9999 |

Assigned strings must be EMT (stamp, restricted form or `mjd…`) and are parsed strictly; any other
string becomes `nil`, as Rails does with an unparseable date, so add `validates :happened_at,
presence: true` where that matters. A bare number raises `ArgumentError` (its unit would be a guess).

Tested on SQLite, PostgreSQL 17 (`timestamptz(6)`) and MySQL 8.0 (`datetime(6)`). The `:time` storage can only
hold what the column type can: PostgreSQL from 4713 BC, MySQL from year 1 to 9999 (and the `mysql2` driver drops
the microseconds of values in the last second of 9999); outside that the INSERT raises, so use `:string` for
far-away dates. Keep Rails' default `default_timezone = :utc`: with `:local`, Rails itself shifts every datetime
written to a PostgreSQL `timestamptz` column when the process zone differs from the session zone.

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host`, and **Ruby's `URI::MailTo::EMAIL_REGEXP` accepts it**
(so does `validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }` in Rails; ActiveModel has
no e-mail validator of its own). The test suite records this. Guard with:

```ruby
EarthMetricTime.stamp_like?("2026@346.534")   # => true: do not treat as e-mail, link or mention

# ActiveModel, after require "earthmetrictime/active_support"
validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, not_emt_stamp: true
```

Never put a stamp straight after `//` in a URL (`http://2026@046.534/` is user `2026` at a host);
use `t.url` in the path or query. Keep machine logs on ISO 8601 UTC and add the stamp as an extra
field, because e-mail-redacting log scrubbers will delete it. In HTML and Markdown show stamps in
`<code>`/`<time>`.

## Tests

```sh
bundle install && bundle exec rake test     # from libs/ruby, inside the repository
```

The suite reads `../../vectors/vectors.json` from the repository. See `STATUS.md` for what has
been run.
