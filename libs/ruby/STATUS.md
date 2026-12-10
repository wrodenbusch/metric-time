# Status — libs/ruby (`earthmetrictime` gem 0.1.0)

Verified on 2026-12-10 in official Docker images on Linux x86_64, against vectors `1.0-draft2`
(parsing returns the earliest nanosecond inside the named interval). Nothing was published.

## What was run

| Command (from `libs/ruby`, repo root mounted) | Ruby | Result |
|---|---|---|
| `bundle install && bundle exec rake test` | 3.3.14, minitest 5.27.0, activesupport + activemodel 8.1.4.1 | 44 runs, 455 392 assertions, 0 failures, 0 errors, 0 skips |
| `ruby -w -Ilib -Itest -e 'Dir["test/*_test.rb"].sort.each { \|f\| require "./" + f }'` (no Bundler, no gems) | 2.7.8 | 44 runs, 442 207 assertions, 0 failures, 0 errors, **5 skips** (the 5 ActiveSupport/ActiveModel tests: gems absent) |
| `gem build earthmetrictime.gemspec`, `gem install --local`, README example run against the installed gem outside the source tree | 3.3.14 | built, installed, printed the documented output |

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
- Adapters, on all 6 576 rows each: `Time` round trip; `Date` round trip (to the UTC day);
  `DateTime` round trip (also via a +05:45 offset); `ActiveSupport::TimeWithZone` round trip
  (Ruby 3.3 only).
- Independent cross-check on all 6 576 rows: `week_year`, `week + 1`, `weekday + 1` equal Ruby's own
  `Time#strftime("%G %V %u")` and `Date#cwyear/cweek/cwday`; `mjd_day` equals `Date#mjd`.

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
- The ActiveSupport/ActiveModel integration ran only on Ruby 3.3.14 with version 8.1.4.1. Older Rails
  versions were not run. It was exercised with the two gems alone, not inside a booted Rails app
  (no Railtie is provided; `require "earthmetrictime/active_support"` is manual).
- No ActiveRecord attribute type or JSON serializer is provided. A lossless text encoding is
  `stamp(14)` or more digits (18 maximum); the default `to_s` is 5 digits and is a reading, not a
  lossless encoding.
- Duration strings are formatted but not parsed (the reference defines no duration parser).
- Not published to rubygems.org; the install line in the README is therefore untested against the
  registry.

## Licence

The owner has not chosen a licence. The gemspec says `license = "Nonstandard"` (RubyGems' value for
"not an SPDX licence") and no LICENSE file is included.
