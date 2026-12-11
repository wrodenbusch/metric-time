# Status — libs/ruby (`earthmetrictime` gem 0.1.0)

Verified on 2026-12-11 in official Docker images on Linux x86_64, against vectors `1.0-draft7`:
every vector section passes in full on Ruby 3.3 (89 tests, 0 failures, 0 skips) and Ruby 2.7,
including draft 7's deciday and centiday units, durations in words ("2 centi") and moons, and
draft 6's dates in words and weekday recurrences. The gem builds
with no warnings and ships its MIT and Apache-2.0 licence texts. It is not yet published to
rubygems.org.

## What was run

| Command (from `libs/ruby`, repo root mounted) | Ruby | Result |
|---|---|---|
| `bundle install && bundle exec rake test` | 3.3, minitest 5.27.0, activesupport + activemodel + activerecord + railties 8.1.4.1, sqlite3 2.10.2 | 89 runs, 502 714 assertions, 0 failures, 0 errors, 0 skips |
| `test/run-db.sh` (run before the draft 6 and 7 changes, which do not touch the attribute type or `Instant` storage; not re-run): `test/rails_type_test.rb` against throwaway **PostgreSQL 17.12** and **MySQL 8.0.46** containers on a private docker network (pg 1.7.1, mysql2 0.5.7, Rails 8.1.4.1) | 3.3 | PostgreSQL: 11 runs, 26 435 assertions, 0 failures, 0 skips. MySQL: 11 runs, 25 709 assertions, 0 failures, 0 skips |
| `ruby -w -Ilib -Itest -e 'Dir["test/*_test.rb"].sort.each { \|f\| require "./" + f }'` (no Bundler, no gems) | 2.7 | 89 runs, 462 912 assertions, 0 failures, 0 errors, **16 skips** (the 6 ActiveSupport/ActiveModel tests and the 10 attribute-type/Railtie tests: gems absent) |
| `gem build earthmetrictime.gemspec` (RubyGems' packaging step; nothing pushed), `gem spec … files`, `gem install --local`, a script using the installed gem outside the source tree (stamp, `words`, `words(:display)`, `next_quarterly`) | 3.3 | built with no warnings; the file list contains `LICENSE-MIT`, `LICENSE-APACHE`, `CHANGELOG.md`, `README.md`, `STATUS.md` and the 13 `lib` files; metadata has `rubygems_mfa_required`, source, bug-tracker and changelog URIs; installed and printed `2 centi` for `parse_duration("2cd").words`, `moon 13, day 11, 2026` and `CENTIDAY` = 864000000000 (run 2026-12-11; the draft 6 words and recurrence output was checked the same way on 2026-12-10) |

## Vector coverage (`../../vectors/vectors.json`, read from the file, nothing copied)

- `instants`: **6 576 of 6 576 rows, none skipped**, all 10 fields and all 14 written forms compared
  row-for-row; plus `parse(format(t, p)) <= t < parse(...) + 10^-p day` on every row for 8 forms.
- `roundtrip` (spec draft 2): **407 of 407 rows** at 12, 14 and 18 digits: `stamp`/`mjd` format equal
  to the row, `parse` of the stamp, MJD, restricted and URL forms equal to `parsedN`,
  `format(parse(s), p) == s`, and `time18` formatted and parsed back to the row's `ns_of_day`.
  In addition, on all 6 576 `instants` rows: `parse(format(t, p)) == t` at 14 and 18 digits (stamp,
  MJD, restricted, URL, time alone) and `format(parse(s), p) == s` at 12 and 13 digits. The core and
  `Time` are nanosecond resolution and every parser returns an `Instant`, so the rule is applied at
  nanosecond resolution only; no coarser-resolution variant exists in this gem.
- `parse_ok` 29/29, `parse_bad` 41/41 rejected, `parse_url_ok` 3/3, `time_ok` 9/9, `time_bad` 17/17
  rejected, `years` 863/863, `plus_years` 9/9 (clamp mode, and the raise mode on the 2 clamped rows),
  `durations` 9/9. The test asserts each of these counts, so a truncated file fails.
- `duration_ok` (spec draft 3): **17/17** parse to the row's nanoseconds (also when the same text
  arrives in ISO-8859-1 or UTF-16); `duration_bad`: **20/20** rejected with `ParseError`. Every
  string in `durations` parses back to the same reading, and each of its 9 values parses back
  exactly from 14 or more fraction digits of a day.
- `duration_roundtrip` (spec draft 5): **200/200 rows**, five forms each (`d18`, `d14`, `md15`,
  `ud12`, `d6`): format equals the row, parse equals `parsed_*`, `format(parse(s)) == s`.
- `spoken` (spec draft 4): **1000/1000**, through `EarthMetricTime.spoken(millidays)` and through
  `Instant#spoken` on an instant inside each milliday.
- `ActiveSupport::Duration` (Ruby 3.3 run only): `to_active_support` then `from_active_support`
  gives back the same nanoseconds on all 200 `duration_roundtrip` rows and all 17 `duration_ok` rows.
- Adapters, on all 6 576 rows each: `Time` round trip; `Date` round trip (to the UTC day);
  `DateTime` round trip (also via a +05:45 offset); `ActiveSupport::TimeWithZone` round trip
  (Ruby 3.3 only).
- **Draft 6 (SPEC §3a)**, `test/vectors_test.rb`, counts asserted:
  - `words` **377/377**: the six labels and all six written styles equal the row, through
    `EarthMetricTime.labels`/`words` and through an `Instant` at the last nanosecond of that day;
    every style except `display` reads back to the same day with `Words.parse` and
    `EarthMetricTime.parse_words`; "Fall" rows also read back with "Autumn"; the display line is rejected.
  - `words_bad` **17/17** rejected with `ParseError`.
  - `recur_quarter` **60/60**, `recur_year` **25/25**, `next_quarterly` **60/60** (both the
    nanosecond form and the `Instant` form).
  - `test/words_test.rb` adds the SPEC text's own examples, the leap week (`nil` quarter labels,
    "leap Thursday 2026"), ordinal suffixes, argument errors, and `next_quarterly` strictly-after
    and across the year end.
- **Draft 7 (SPEC §3b and the moons of §3a)**, counts asserted:
  - `units` **5/5**: `EarthMetricTime::DAY`, `DECIDAY`, `CENTIDAY`, `MILLIDAY`, `MICRODAY` (Integer
    ns) and `EarthMetricTime::UNITS` equal the rows; `1<symbol>` parses to each.
  - `duration_units` **52/52**, six forms each (`dd0`, `dd3`, `dd13`, `cd0`, `cd2`, `cd12`): format
    equals the row, parse equals `parsed_*`, and format of the parse gives the string back.
  - `duration_words` **50/50**, every column (both `auto` styles and every explicit unit, style and
    precision) through `Duration#words` and `EarthMetricTime.duration_words`; every string reads back.
  - `duration_words_ok` **19/19**; `duration_words_bad` **24/24** rejected with `ParseError`.
  - `moons` **377/377**: `moon`, `day_of_moon` (via `labels` and `Instant`), the `:moon` words style,
    and reading it back; `moons_bad` **14/14** rejected.
  - `duration_ok` now **27/27** (10 `dd`/`cd` cases added) and `duration_bad` **26/26**.
- `test/packaging_test.rb`: the gemspec ships both licence texts, no shipped file says there is no
  licence, and the metadata URIs and MFA flag are set (regression tests for the 2026-12-10 review).
- Independent cross-check on all 6 576 rows: `week_year`, `week + 1`, `weekday + 1` equal Ruby's own
  `Time#strftime("%G %V %u")` and `Date#cwyear/cweek/cwday`; `mjd_day` equals `Date#mjd`.

## Rails attribute type and Railtie — what was exercised

- `EarthMetricTime::InstantType` (`:emt_instant`), in-process, ActiveModel and ActiveRecord 8.1.4.1
  with in-memory SQLite: registration in both registries; casting from `Instant`, stamp, restricted
  and MJD strings, `Time` (UTC and offset), `DateTime`, `Date`; non-EMT strings become `nil`; bare
  numbers raise; `where`, `order`, `pluck`, dirty tracking, `nil`; under `default_timezone = :local` with
  `TZ=Asia/Kathmandu` the type stores and returns exactly what a plain Rails datetime attribute does
  (on SQLite and MySQL the instant is unchanged; see PostgreSQL below).
- Precision, on **all 6 576 vector instants** written and read back through both storages:
  `storage: :string` returns every instant exactly (nanoseconds); `storage: :time` on a
  `datetime(6)` column returns the instant **floored to the microsecond** on every row (2 769 rows
  are whole microseconds and come back exactly). The raw column values are asserted too.
- The Railtie was exercised in a **really booted minimal Rails 8.1.4.1 application** (a child
  process: `rails`, `active_model/railtie`, `active_record/railtie`, then the gem; `initialize!`;
  SQLite via `DATABASE_URL`): the type is not loaded before boot, is registered in both registries
  after it, a record round-trips, and neither `Time` nor `TimeWithZone` gains `to_emt`.
- **Real database servers** (`test/run-db.sh`; the same test file, connection taken from `EMT_DATABASE_URL`). Both
  storages, every vector instant, and the Railtie boot test run under each adapter:
  - **PostgreSQL 17, `timestamptz(6)`**: 6 572 of the 6 576 vector instants round-trip floored to the microsecond
    (2 769 exactly); the other 4 lie before 4713 BC, outside the type, and an INSERT of such an instant raises
    (asserted). BC dates and five-digit years work through Rails' PostgreSQL adapter. A sample of rows is also read
    back with `to_char(at AT TIME ZONE 'UTC', …)` so the server itself, not only Rails, confirms the instant.
  - **MySQL 8.0, `datetime(6)`**: 6 208 instants round-trip floored to the microsecond (2 657 exactly). Tested range
    0001-01-01 up to the last second of 9999: MySQL documents 1000-01-01 as the start of its supported range, but
    the 128 vector rows in years 1–999 stored and read back correctly. An instant before year 1 raises on INSERT
    (asserted). **Driver limitation found:** for values in the last second of year 9999 the `mysql2` driver returns
    a `DateTime` without microseconds, so `9999-12-31 23:59:59.999999` is stored correctly by the server but read
    back as `…59.000000`; the one vector row there is excluded from the count and the behaviour is printed by the test.
  - **String column** (`storage: :string`, `varchar(40)`): all 6 576 instants exact to the nanosecond on both servers.
  - **`default_timezone = :local` on PostgreSQL**: Rails writes wall-clock text in the Ruby process's zone and
    PostgreSQL reads it in the session zone, so when the two differ every datetime attribute shifts — observed
    `2026@346.534` stored as `2026@346.773` with `TZ=Asia/Kathmandu` against a UTC session, identically for a plain
    Rails attribute and for `:emt_instant` (asserted equal). This is Rails' behaviour, not something the type can
    correct; with the zones equal nothing moves (asserted). Use the default `:utc`.
  - The Railtie boot test (a really booted minimal Rails application) ran with each server as its database.
- Not exercised: a generated full Rails app (`rails new`), `Bundler.require` ordering in such an
  app, eager loading in production mode, form helpers, migrations/schema dumps with the type,
  fixtures; MariaDB, the `trilogy` MySQL driver, PostgreSQL `timestamp without time zone` columns.

## SPEC §4 guards — what the tests found

- **`URI::MailTo::EMAIL_REGEXP` accepts `2026@346.534`, `2026@046.534` and `2026@100.5`** (Ruby 2.7.8
  and 3.3.14). This cannot be fixed from a gem; the test asserts the hazard exists (so it fails
  loudly if Ruby ever changes) and asserts that `EarthMetricTime.stamp_like?` catches all three.
- ActiveModel 8.1 ships no e-mail validator. `validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }`
  accepts the three stamps (asserted); adding the gem's `not_emt_stamp: true` rejects them (asserted).
- `URI.parse("http://2026@046.534/")` yields userinfo `2026`, host `046.534` (asserted); the `url`
  form placed in a path or query yields no userinfo and round-trips through `parse_url` (asserted).

## Not verified / not done

- Ruby versions other than 2.7.8 and 3.3.14 were not run (3.0–3.2, 3.4+, JRuby, TruffleRuby).
  `required_ruby_version` is `>= 2.7` on the strength of the 2.7.8 run.
- The ActiveSupport/ActiveModel/ActiveRecord integration ran only on Ruby 3.3 with version 8.1.4.1
  (against SQLite, PostgreSQL 17 and MySQL 8.0). Older Rails versions were not run.
- No JSON serializer is provided. A lossless text encoding is `stamp(14)` or more digits (18
  maximum); the default `to_s` is 5 digits and is a reading, not a lossless encoding.
- `to_active_support` builds a seconds-only `ActiveSupport::Duration` holding an Integer or a
  Rational. Arithmetic with it was checked only as `Time + duration` on one case; how every
  ActiveSupport API treats a Rational-valued duration was not explored.
- `spoken` is English only.
- Dates in words are English only (SPEC §3a: other languages come later).
- Not yet published to rubygems.org, so `gem install earthmetrictime` in the README has not been
  run against the registry.

## Licence

Dual-licensed under MIT OR Apache-2.0, at your option; see `LICENSE-MIT` and `LICENSE-APACHE`.
Both texts are in the built gem.
