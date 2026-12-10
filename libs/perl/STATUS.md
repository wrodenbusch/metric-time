# Status — libs/perl (Time::EarthMetric 0.1.0)

Tested against specification 1.0 draft 5; not published. Nothing here has been uploaded to CPAN.

## What was run

| Where | Command | Result |
|---|---|---|
| Local perl 5.38.2 (no DateTime, no Email::Valid) | `prove -r t` | 4 files, 128 top-level tests, all pass; the DateTime and Email::Valid subtests skip |
| `perl:5.38` Docker image (5.38.5) + DateTime, Email::Valid, Net::Domain::TLD from CPAN | `perl Makefile.PL && make test`, `make disttest` | 4 files, 124 tests, all pass, nothing skipped (before the 2026-12-10 `epoch_ms` fix; not re-run in this image since); the built tarball passes its own tests |
| `perl:5.26` Docker image (5.26.3), core modules only | `prove t` | 128 tests pass (DateTime and Email::Valid subtests skip) |

`t/01-vectors.t` reads the shared `vectors/vectors.json` (repository root, or `$EMT_VECTORS`) and pins
the size of every section, so a partial file cannot pass:

- `instants`: all **6576 rows, none skipped**, 24 values per row (the nine fields, `unix_ns` round trip and
  all fourteen written forms), plus `from_fields`, the parse/format interval property at 9 digits for the stamp,
  restricted and MJD forms, and `parse_url`. 1279 rows lie outside a signed 64-bit nanosecond count; they take
  the `Math::BigInt` path at the `unix_ns` boundary only and are tested like the rest.
- `roundtrip` (draft 2): all **407 rows** at 12, 14 and 18 digits — `stamp`/`mjd` format, `parse` of stamp, MJD,
  restricted and URL forms equal to `parsedN`, `format(parse(s)) eq s`, and `time18` formatted and parsed. In
  addition, over all 6576 instants: `parse(format(t, p)) == t` at 14 and 18 digits and `format(parse(s), p) eq s`
  at 11, 12 and 13 digits, for stamps and MJD.
- `duration_ok` 17 (native integer result, or `Math::BigInt` for the one row beyond 18 digits) and `duration_bad`
  20, all rejected (draft 3).
- `duration_roundtrip` (draft 5): all **200 rows × 5 forms** (d18, d14, md15, ud12, d6) — formatting, parsing to
  `parsed_*`, and `format(parse(s)) eq s`; the nine `durations` rows survive 14 digits of a day exactly.
- `spoken` (draft 4): all **1000 rows**, plus the method form and the out-of-range refusals.
- `parse_ok` 29, `parse_bad` 41 (all rejected), `parse_url_ok` 3, `time_ok` 9, `time_bad` 17 (all rejected),
  `years` 863, `plus_years` 9 (clamp mode and error mode), `durations` 9 (native and `Math::BigInt` paths).

Adapters (`t/03-adapters.t`), over all 6576 rows:

- `DateTime`: exact nanosecond round trip on every row, and DateTime's own `week_year`, `week_number`,
  `day_of_week` and Rata Die day agree with EMT on every row. Run only in the Docker image.
- `Time::Piece`: round trip equals the instant floored to the second on every row (1967 rows are whole
  seconds and round-trip exactly); the C library's `strftime('%G %V %u')` agrees on the 6086 rows with
  week-years 1000–9999.

SPEC §4 guard (`t/04-guards.t`): `Email::Valid->address` **accepts** `2026@346.534`, `2026@046.534` and
`2026@100.5` with its default settings. The test pins that as a known hazard, and asserts that
`looks_like_stamp` catches all three and that `-tldcheck => 1` rejects them.

## Not verified

- Perls older than 5.26. `Makefile.PL` declares 5.10 as the minimum and the code avoids newer syntax, but the
  official images for older perls can no longer be pulled, so this is a claim, not a test result.
- 32-bit perls: the module refuses to load without 64-bit integers; that refusal has not been exercised.
- Windows and macOS.
- `now()` is checked only against `time()` to within two seconds. Nothing in this distribution sets a clock.

## Deliberate limits

- Parsing returns the earliest nanosecond inside the written interval (draft 2). The core is nanosecond
  resolution throughout, so no coarser-resolution variant of the rule exists here; `Time::Piece` conversion is an
  adapter and floors to the second. Fractions of 12 or more digits are parsed with `Math::BigInt`.

- Week-years beyond ±999 999 999 are refused (so that all arithmetic stays inside 64-bit integers).
- A CPAN tarball would not contain `vectors/vectors.json`; `t/01-vectors.t` and `t/03-adapters.t` need
  `EMT_VECTORS` pointing at it when run outside the repository. Decide before publishing whether to ship a copy.
- `parse_duration` always computes with `Math::BigInt` (and returns a native integer when the result fits 18 digits).
- `diff_ns` returns a native integer under about 290 years and a `Math::BigInt` beyond.
- Licence: none chosen by the owner. `Makefile.PL` says `LICENSE => 'restricted'`; there is no LICENSE file.
