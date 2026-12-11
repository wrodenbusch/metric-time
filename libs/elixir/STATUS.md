# Status — Elixir library (`libs/elixir`)

The Elixir library implements SPEC draft 7 and passes every section of the shared vectors (spec_version
`1.0-draft7`), including the new duration-unit, durations-in-words and moon sections: 59 tests (28
doctests, 31 tests) pass on Elixir 1.20.5 / OTP 29, with the PostgreSQL test excluded unless a database
is supplied. `mix hex.build` and `mix docs` both succeed. It is not yet published to Hex.

Everything below was run on Linux x86-64 in official `elixir` Docker images. The draft-7 run was on
2026-12-11; rows marked as earlier runs were not repeated.

## Verified

| What | How | Result |
|---|---|---|
| Formatting, warnings | `mix format --check-formatted`, `MIX_ENV=test mix compile --force --warnings-as-errors`, `mix test --warnings-as-errors` (Elixir 1.20.5 / OTP 29) | clean |
| Draft 7 vector sections | same run | **5 `units`** (names, symbols, nanoseconds of the five constants), **52 `duration_units`** (each formatted at dd0/dd3/dd13/cd0/cd2/cd12 and parsed back), **50 `duration_words`** (all 14 unit/style/precision columns per row, and each read back), **19 `duration_words_ok`**, **24 `duration_words_bad`** rejected, **377 `moons`** (labels, `:moon` words, read back), **14 `moons_bad`** rejected; the changed **27 `duration_ok`** and **26 `duration_bad`**. `spec_version/0` equals the file's `1.0-draft7`. |
| Shared vectors, read from `../../vectors/vectors.json` with the built-in `JSON` (never copied) | `mix test` | **6576 of 6576 instants pass field-for-field, 0 skipped**; all 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 17 `duration_ok`, 20 `duration_bad`, 200 `duration_roundtrip`, 1000 `spoken` pass (`duration_ok`/`duration_bad` now 27/26, see above); and the draft-6 sections: **377 `words`** (labels, all six styles, and reading every style except `display` back, plus "Autumn" for every "Fall" row), **17 `words_bad`** rejected, **60 `recur_quarter`**, **25 `recur_year`**, **60 `next_quarterly`**. The row count of every section is asserted. |
| Test totals | same run | **59 passed (28 doctests, 31 tests), 1 excluded** (the PostgreSQL test). |
| Elixir 1.18 floor (earlier draft-6 run) | the draft-6 suite in `elixir:1.18-otp-28` | Elixir 1.18.6 / OTP 28: 0 failures (see below); not repeated for draft 7 |
| Regression tests for the pre-release review | same run | `plus_years/3` option checking and out-of-range error tuples; `inspect/1` prints the shortest exact stamp (14 digits, not 18); `year_start/1`, `year_length/1`, `long_year?/1` raise `ArgumentError`; `max/0` is documented; `emt -p x now` prints one error line and exits 1. |
| `DateTime`, `NaiveDateTime`, `Date` | same run | 6384 instants round-trip (to the microsecond) and agree with `Date.day_of_week/1` and Erlang's `:calendar.iso_week_number/1`; **192 are outside DateTime's range** (years beyond ±9999) and are checked to return `{:error, :out_of_range}`. |
| `~E` sigil, `Inspect`, `JSON.Encoder` | same run | `inspect/1` output evaluates back to the same instant for the 407 `roundtrip` rows and 30,000 random instants; JSON round-trips exactly. |
| Properties | same run | 30,000 random instants × random precision 0–18: parse(format) lands in the interval, exactly from 14 digits; format(parse(s)) == s. |
| SPEC §4 guards | same run | `stamp?/1` on the spec examples; `URI.parse` shows a stamp after `//` is userinfo + host; the URL form equals `URI.encode_www_form/1`. |
| README examples | `mix run` of the README's draft-6 and draft-7 examples | every commented result matches. |
| Hex package (dry run) | `mix hex.build` (never published) | builds `earth_metric_time-0.1.0.tar`: `lib/**`, `.formatter.exs`, `mix.exs`, `README.md`, `STATUS.md`, `CHANGELOG.md`, `LICENSE-MIT`, `LICENSE-APACHE`; licences MIT, Apache-2.0; ecto and jason optional; links to GitHub, the issue tracker, the spec and the website. |
| Documentation | `mix docs` (ex_doc 0.40.5) | generates HTML, EPUB and `llms.txt` with no warnings; README, changelog, status and both licences are extras; source links point into `libs/elixir/` on GitHub. |
| `Ecto.Type`s against a real database (earlier draft-5 run; the Ecto code is unchanged since) | `EMT_TEST_DATABASE_URL=ecto://… mix test` with ecto 3.15, ecto_sql and postgrex, against **PostgreSQL 17** in a throwaway container | **6380 of the 6576 vector instants** stored in `timestamptz` through `EarthMetricTime.Ecto.Instant` and read back to the microsecond (floored); the other **196 cannot be stored** (192 beyond `DateTime`'s years ±9999, 4 before PostgreSQL's 4713 BC; checked to be rejected). 5297 exact through `EarthMetricTime.Ecto.UnixNanos`; PostgreSQL's `IYYY IW ID` agrees on the 6209 stored rows with week-year ≥ 1; `ORDER BY`, typed parameters and changeset casting of a stamp work. |
| `Jason.Encoder` | same run (jason 1.4.5) | encodes the 18-digit stamp; round-trips exactly |
| Core without the optional dependencies (earlier draft-5 run) | a copy with ecto, jason and postgrex removed from `mix.exs` | compiled and passed its 30 tests |
| Command-line tool | `mix escript.build`, run by hand; `emt batch` and the `-p` error path in `test/cli_test.exs` | works |
| Cross-language (earlier draft-5 run) | `python3 libs/cpp/tests/crosscheck.py elixir=libs/cpp/tests/drivers/elixir-batch.sh go=…` (seeds 1 and 2, 150,000 cases each) | 246,758 + 246,713 answers identical to `reference/emt_ref.py`. The batch protocol has no draft-6 or draft-7 requests (except `duration` now also taking `dd`/`cd`), so words, recurrences, durations in words and moons are covered by the vectors only. |

### Elixir 1.18

Earlier run (2026-12-10, draft 6; not repeated for draft 7): the whole draft-6 suite, in a copy of the library with its own dependency fetch, in the official
`elixir:1.18-otp-28` image (pulled for this run and removed afterwards): **Elixir 1.18.6 / OTP 28**,
`MIX_ENV=test mix compile --warnings-as-errors` clean, `mix test` reports "25 doctests, 25 tests, 0
failures, 1 excluded" (1.18 counts the excluded PostgreSQL test among the 25; 1.20 reports the same
run as 24 + 1 excluded). So the `~> 1.18` floor in `mix.exs` holds.

## Not verified

- Elixir 1.19, and OTP 27 with any Elixir version. Draft 7 was run only on Elixir 1.20.5 / OTP 29.
- The PostgreSQL test was not re-run after the draft-6 changes (they do not touch the Ecto code).
  Only PostgreSQL was tried, not MySQL or SQLite adapters. The `ecto ~> 3.11` lower bound was never
  tested; only ecto 3.15 was.
- No Phoenix integration (there is no `Phoenix.HTML.Safe` implementation; use `to_string/1`).
- Dialyzer and Credo were not run (they are not in the image).
- `EarthMetricTime.now/0` was only checked to be a plausible current time.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999 (`{:error, :out_of_range}`), including in
  `parse_words/1` and the recurrence functions.
- Formatting precision is limited to 0–18 fraction digits (`ArgumentError` otherwise).
- Where the reference raises `ValueError`, the parsers and recurrence functions return
  `{:error, :invalid_format}` or `{:error, :out_of_range}`, with `!` variants that raise
  `ArgumentError`.

## Before publishing (owner)

- Choose the Hex account that will own `earth_metric_time` (the name was free on 2026-12-10), then
  run `mix hex.publish`.
- Tag the release `v0.1.0` in the main repository: the docs' source links assume that tag
  (`TODO(owner)` in `mix.exs`).
- Optionally add maintainer names to `package` in `mix.exs` (none are listed).

## Licence

Dual-licensed MIT OR Apache-2.0 (`LICENSE-MIT`, `LICENSE-APACHE`); both texts ship in the Hex package.
