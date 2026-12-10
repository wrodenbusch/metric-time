# Status — Elixir library (`libs/elixir`)

Everything below was run on Linux x86-64 with Elixir 1.20.5 on Erlang/OTP 29 (official `elixir`
image). No other version or platform was tried.

## Verified

| What | How | Result |
|---|---|---|
| Formatting, warnings | `mix format --check-formatted`, `mix compile --warnings-as-errors`, `mix test --warnings-as-errors` | clean |
| Shared vectors, read from `../../vectors/vectors.json` with the built-in `JSON` | `mix test` | **6576 of 6576 instants pass field-for-field, 0 skipped**; all 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 17 `duration_ok`, 20 `duration_bad`, 200 `duration_roundtrip` (SPEC draft 5), 1000 `spoken` pass. 33 tests (15 tests, 18 doctests), all passing, with the database test excluded; re-run 2026-12-10 after adding the `emt batch` non-Latin-1 regression test (`test/cli_test.exs`). |
| `DateTime`, `NaiveDateTime`, `Date` | same run | 6384 instants round-trip (to the microsecond) and agree with `Date.day_of_week/1` and Erlang's `:calendar.iso_week_number/1`; **192 are outside DateTime's range** (years beyond ±9999) and are checked to return `{:error, :out_of_range}`. |
| `Ecto.Type`s against a real database | `EMT_TEST_DATABASE_URL=ecto://… mix test` with ecto 3.15, ecto_sql and postgrex, against **PostgreSQL 17** in a throwaway container (private network, no published port, removed afterwards) | **6380 of the 6576 vector instants** stored in `timestamptz` through `EarthMetricTime.Ecto.Instant` and read back to the microsecond (floored); the other **196 cannot be stored**: 192 are beyond `DateTime`'s years ±9999 and 4 are before PostgreSQL's 4713 BC (those are checked to be rejected by the server). 5297 exact through `EarthMetricTime.Ecto.UnixNanos`; PostgreSQL's own `IYYY IW ID` agrees on the 6209 stored rows with week-year ≥ 1; `ORDER BY`, typed query parameters and changeset casting of a stamp string work. |
| `Jason.Encoder` | same run (jason 1.4.5) | encodes the 18-digit stamp; round-trips exactly |
| Core without the optional dependencies | a copy of the library with ecto, jason and postgrex removed from `mix.exs` | compiles and passes its 30 tests |
| `~E` sigil, `Inspect`, `JSON.Encoder` | same run | `inspect/1` output evaluates back to the same instant for the 407 `roundtrip` rows and 30,000 random instants; JSON round-trips exactly. |
| Properties | same run | 30,000 random instants × random precision 0–18: parse(format) lands in the interval, exactly from 14 digits; format(parse(s)) == s. |
| SPEC §4 guards | same run | `stamp?/1` on the spec examples; `URI.parse` shows a stamp after `//` is userinfo + host; the URL form equals `URI.encode_www_form/1`. |
| Documentation examples | same run | 18 doctests |
| Command-line tool | `mix escript.build`, run by hand | works |
| Cross-language | `python3 libs/cpp/tests/crosscheck.py elixir=libs/cpp/tests/drivers/elixir-batch.sh go=…` (seeds 1 and 2, 150,000 cases each) | 246,758 + 246,713 answers identical to `reference/emt_ref.py`; stamps formatted by Elixir parse identically in Go and vice versa. |

## Not verified

- Elixir versions other than 1.20.5 / OTP 29. `mix.exs` says `~> 1.18` because the built-in `JSON`
  module arrived in 1.18; 1.18 and 1.19 were not tried.
- Without `EMT_TEST_DATABASE_URL` the Ecto/PostgreSQL test is excluded (the run says so). Only PostgreSQL was tried, not MySQL or SQLite adapters. No Phoenix integration.
- Dialyzer and Credo were not run (they are not in the image).
- `EarthMetricTime.now/0` was only checked to be a plausible current time.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999 (`{:error, :out_of_range}`).
- Formatting precision is limited to 0–18 fraction digits (`ArgumentError` otherwise).

## Licence

The owner has not chosen a licence: `mix.exs` has `licenses: []` and there is no LICENSE file, so the
package cannot be published to Hex as it stands.
