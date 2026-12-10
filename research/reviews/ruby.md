# Pre-release review: `libs/ruby` (`earthmetrictime` gem 0.1.0)

**Verdict: READY AFTER FIXES.** The code is correct: it matches the reference and passes every vector. What blocks release is packaging. The published gem would carry contradictory licence statements and no licence text. Each fix is a one-line edit.

Reviewed 2026-12-10 against SPEC 1.0 draft 5, `reference/emt_ref.py` and `vectors/vectors.json`. Read-only: I built and tested in a temporary copy under `/tmp/rbrev` and changed nothing in the repository.

## What I ran

| Run | Result |
|---|---|
| `ruby:3.3`: `bundle install && bundle exec rake test` (Rails 8.1 group included) | 62 runs, 488 120 assertions, 0 failures, 0 errors, 0 skips (same as STATUS.md) |
| `ruby:2.7`: `ruby -w -Ilib -Itest` with no gems | 62 runs, 448 328 assertions, 0 failures, 16 skips (Rails gems absent; same as STATUS.md) |
| `gem build` + `gem install --local`, then the README examples run outside the tree | Built with no warnings. Every README example printed what the README says, except one nit below |
| rubygems.org API lookup (read-only) | `earthmetrictime`, `earth_metric_time`, `earth-metric-time`, `metrictime` and `emtime` all return 404, so the name appears free |
| `https://earthmetrictime.com` | HTTP 200 |
| Hostile-input timing: 10^6-digit year, duration and MJD strings | 0.09 to 0.15 s each. Linear, no ReDoS |

The vectors test reads the real file (`test/test_helper.rb:8`) and asserts the row count of every section, for example `EXPECTED_INSTANTS = 6576` and `assert_equal 41, Vectors["parse_bad"].size`. A truncated file therefore fails. No rows are skipped, because Ruby integers are arbitrary precision.

## Correctness against SPEC and the reference (no findings)

- **Floor division.** Ruby's `Integer#/`, `%` and `divmod` floor, and every entry point calls `Calendar.int!`, so no Float or Rational can reach the arithmetic. `calendar.rb`, `format.rb` and `duration.rb` are line-for-line ports of `emt_ref.py`.
- **Truncation.** `frac_digits` and `mjd` floor. `Duration#format` truncates toward zero and suppresses `-0` exactly as the reference does (`Duration.new(-1).format` gives `"0.000d"`).
- **Earliest-instant rule.** `Format.earliest` (`format.rb:68`) is identical to `_earliest`, and the same rule is applied to duration magnitudes (`duration.rb:48`).
- **Strictness.** The regexes match the reference and use `\z`, so a trailing newline is rejected (checked). Non-ASCII digits are rejected (checked). `-0000` and leading-zero years and day counts are rejected, and so is `mjd-0`.
- **Range limits.** Unbounded (bignum), as the reference is.
- **Naming.** There is no `year` method anywhere (`respond_to?(:year)` is false). `week_year` is used throughout, including in `to_h` and `deconstruct_keys`.
- **No floats.** Floats are refused everywhere. `to_active_support` uses an Integer or a Rational.

## Blockers

1. **The shipped gem says it has no licence.** `STATUS.md:110-113` reads "The owner has not chosen a licence. The gemspec says `license = "Nonstandard"` … and no LICENSE file is included." `STATUS.md` is in `spec.files` (`earthmetrictime.gemspec:17`), so this text ships inside the gem and contradicts `spec.licenses = ["MIT", "Apache-2.0"]`. The statement went stale with commit da6d34c.
   **Fix:** replace the section with "Dual-licensed under MIT OR Apache-2.0, at your option; see `LICENSE-MIT` and `LICENSE-APACHE`."
2. **The licence texts are not in the gem.** `earthmetrictime.gemspec:17` is `spec.files = Dir["lib/**/*.rb"] + %w[README.md STATUS.md]`. The built gem's file list (verified with `gem spec … files`) has no `LICENSE-MIT` or `LICENSE-APACHE`. Both licences require their text to travel with copies (MIT: "shall be included in all copies"; Apache-2.0 §4(a)).
   **Fix:** `spec.files = Dir["lib/**/*.rb"] + %w[README.md STATUS.md LICENSE-MIT LICENSE-APACHE]`.

## Should-fix

3. **The README has no licence section.** `README.md` never mentions the licence. **Fix:** add a "## Licence" section at the end saying "MIT OR Apache-2.0, at your option", with links to both files.
4. **The README install text is out of date at publication.** `README.md:15-16` says "Not yet published to rubygems.org; until it is, point the Gemfile at a checkout (`path: "libs/ruby"`)." That path is meaningless to a gem user. **Fix:** at release, replace it with `gem install earthmetrictime` / `gem "earthmetrictime", "~> 0.1"`. Also drop the matching "Not published" bullet at `STATUS.md:107-108`.
5. **Gem metadata is missing supply-chain and discovery fields.** `earthmetrictime.gemspec:16` has only `homepage_uri`. **Fix:** add `"rubygems_mfa_required" => "true"`, so RubyGems refuses pushes and yanks without MFA. Add `"source_code_uri"`, `"bug_tracker_uri"` and `"changelog_uri"` once a public repository exists. The current remote is a tailnet-only Forgejo, so there is no public source URL yet; decide where the source will live before publishing. Also add a short `CHANGELOG.md` with a 0.1.0 entry and put it in `spec.files`.
6. **`SPEC_VERSION` is vague.** `lib/earthmetrictime/version.rb:5` is `"1.0-draft"`, but the gem implements draft 5, and drafts 2 to 5 changed parsing behaviour. **Fix:** `SPEC_VERSION = "1.0-draft5"`, so users can tell which parse rule they have.

## Nits

7. **One README example comment is wrong.** `README.md:82` shows `t.stamp # "2026@346.53412"`, but the `t` built at `README.md:23` gives `"2026@346.53400"` (checked). Lines 84 and 87 have the same mismatch: `time(5)` shows `"534.12emt"` and `mjd` shows `"mjd61384.53412"`. **Fix:** either say the values are illustrative, or use the real outputs.
8. **Rails JSON rendering of an `Instant` is an accident.** `Instant` defines no `as_json` or `to_json`. Under ActiveSupport, `render json: instant` falls back to `instance_values` and emits a hash such as `{"unix_ns":…, "unix_day":…, "week_year":…}`. It is lossless and has no floats, but nobody designed it. **Fix:** either define `as_json` to return `stamp(18)` (lossless per SPEC §3), or document that 0.1 has no JSON form. STATUS already says "No JSON serializer is provided".
9. **Two attribute-type edge cases.** In `active_model_type.rb:96-98`, `cast` raises `ArgumentError` for a Numeric. Because `serialize` calls `cast`, `Event.where(happened_at: 5)` raises as well. That is defensible and documented. In `active_model_type.rb:71`, a string column holding a non-EMT value deserialises silently to `nil`, which can hide corrupt data. **Fix:** consider raising in `deserialize` for `storage: :string`, or at least document the behaviour.
10. **Top-level validator constant.** `active_support.rb:75` defines `NotEmtStampValidator` at the top level. This is how Rails resolves `not_emt_stamp: true`, but it is an unnamespaced constant. Acceptable; mention it in the README.
11. **Ruby 2.7 is still supported.** `required_ruby_version >= 2.7` (`gemspec:15`) matches the tested floor. Ruby 2.7 has been end-of-life since 2023, so consider `>= 3.0` to reduce the support surface. Ruby 3.0 to 3.2 and 3.4 have not been run (STATUS says so).
12. **`EarthMetricTime` uses `module_function`.** `earthmetrictime.rb:17` makes the methods private instance methods as well, so `include EarthMetricTime` imports `now`, `parse` and the others. This is harmless; `extend self` or `class << self` would be the more usual choice for a namespace-only module.

## API design and Ruby idiom (no findings beyond the nits)

- Core classes are not touched by default. `refinements.rb` gives scoped conversions; `core_ext.rb` is an explicit opt-in global patch; `active_support.rb` is opt-in.
- The Railtie loads only when `Rails::Railtie` is defined and registers only the attribute type. STATUS says this was tested in a booted Rails app. Good separation.
- `Instant` is frozen, `Comparable`, and defines consistent `eql?`/`hash`. It supports pattern matching through `deconstruct_keys`, and `Instant - Instant` gives a `Duration`. Field predicates are written `leap_week?` and `long_year?`, the idiomatic form of SPEC's `leap_week` and `long_year`.

## SPEC §4 guards

- §4.1: `stamp_like?` plus the `not_emt_stamp` validator. The tests assert that `URI::MailTo::EMAIL_REGEXP` accepts all three SPEC stamps and that the guard catches them.
- §4.2: `url` uses `%40`, and the tests assert that `http://2026@046.534/` is parsed as userinfo.
- §4.4: `restricted`. §4.5: no float API.
- The README shows stamps in code formatting and gives the log-scrubber advice (§4.3).

Satisfied.

## Security and supply chain

- Zero runtime dependencies (`gemspec` has no `add_dependency`).
- No `eval`, no I/O, no network, no reading of environment variables at runtime.
- The only clock access is reading `Time.now`.
- The gem does not ship `test/run-db.sh` or the tests.
- Parsing is linear in input length; a 10^6-digit input takes about 0.1 s.
- The only gap is the missing `rubygems_mfa_required` (finding 5). Signing the gem is optional and not needed for 0.1.
