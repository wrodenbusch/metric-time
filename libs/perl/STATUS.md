# Status — libs/perl (Time::EarthMetric 0.1)

Time::EarthMetric 0.1 passes every section of the specification 1.0 draft 7 test vectors on perl 5.38 and 5.26, including decidays and centidays, durations in words ("2 centi"), moons, dates in words and quarterly recurrences; the CPAN tarball built with `make dist` passes its own 202 tests with no repository files present. It is not yet published: nothing has been uploaded to CPAN.

## What was run (2026-12-11)

| Where | Command | Result |
|---|---|---|
| Local perl 5.38.2 (no DateTime, no Email::Valid) | `prove -l t` | 5 files, 202 top-level tests, all pass; the DateTime and Email::Valid subtests skip |
| Local perl 5.38.2, copy of the directory outside the repository, `EMT_VECTORS` unset | `perl Makefile.PL && make dist && make disttest` | tarball built; 5 files, 202 tests, all pass from the shipped `t/data/vectors.json` |
| `perl:5.38` Docker image (5.38.5) + DateTime, Email::Valid, Net::Domain::TLD from CPAN | unpack the tarball; `perl Makefile.PL && make && make test`, `EMT_VECTORS` unset | 5 files, 202 tests, all pass, **nothing skipped** |
| `perl:5.26` Docker image (5.26.3), core modules only | unpack the tarball; `perl Makefile.PL && make && make test` | 202 tests pass (DateTime and Email::Valid subtests skip) |

The tests read the vectors from `$EMT_VECTORS`, else the copy shipped in the distribution
(`t/data/vectors.json`), else `vectors/vectors.json` at the repository root. `t/00-vectors-copy.t`
fails inside the repository if the shipped copy is not byte-identical to the repository file; refresh it
with `cp ../../vectors/vectors.json t/data/vectors.json`.

`t/01-vectors.t` checks that `spec_version` is `1.0-draft7` and pins the size of every section, so a
partial file cannot pass:

- `instants`: all **6576 rows, none skipped**, 24 values per row (the nine fields, `unix_ns` round trip and
  all fourteen written forms), plus `from_fields`, the parse/format interval property at 9 digits for the stamp,
  restricted and MJD forms, and `parse_url`. 1279 rows lie outside a signed 64-bit nanosecond count; they take
  the `Math::BigInt` path at the `unix_ns` boundary only and are tested like the rest.
- `roundtrip`: all **407 rows** at 12, 14 and 18 digits — `stamp`/`mjd` format, `parse` of stamp, MJD,
  restricted and URL forms equal to `parsedN`, `format(parse(s)) eq s`, and `time18` formatted and parsed. In
  addition, over all 6576 instants: `parse(format(t, p)) == t` at 14 and 18 digits and `format(parse(s), p) eq s`
  at 11, 12 and 13 digits, for stamps and MJD.
- `words` (draft 6): all **377 rows** (8 in the leap week). Each row checks the six labels as a function,
  as methods and through `$t->labels`; all six written styles as a function and as a method; the default
  style; and that `parse_words` reads the day, quarter, season, year and week forms, and the season form
  with "Autumn", back to the same week-year and day. `from_words` gives 00:00 of that day.
- `words_bad`: all **17** rejected. `recur_quarter` **60**, `recur_year` **25** and `next_quarterly` **60**,
  all equal to the reference, plus the out-of-range refusals.
- Draft 7: `units` **5** (each constant equals the vector, is a native integer, matches its `UNITS` entry,
  and `1<symbol>` parses to it); `duration_units` all **52 rows**, 630 checks (formatting in `dd` and `cd` at
  every listed precision, natively and through `Math::BigInt` for the long rows, and parsing back to
  `parsed_*`); `duration_words` all **50 rows** × 14 forms (auto, and fixed units, in both styles), each also
  read back by `parse_duration_words`; `duration_words_ok` **19**; `duration_words_bad` **24**, all rejected;
  `moons` all **377 rows** (8 in the leap week, with no moon) — `moon` and `day_of_moon` as a function, a method
  and through `labels`, the `moon` words style, and `parse_words` back to the same day; `moons_bad` **14**, all
  rejected.
- `duration_ok` 27 (including `1dd`, `2cd`), `duration_bad` 26 (all rejected), `duration_roundtrip` 200 rows × 5 forms, `spoken` 1000,
  `parse_ok` 29, `parse_bad` 41 (all rejected), `parse_url_ok` 3, `time_ok` 9, `time_bad` 17 (all rejected),
  `years` 863, `plus_years` 9 (clamp mode and error mode), `durations` 9 (native and `Math::BigInt` paths).

Adapters (`t/03-adapters.t`), over all 6576 rows:

- `DateTime`: exact nanosecond round trip on every row, and DateTime's own `week_year`, `week_number`,
  `day_of_week` and Rata Die day agree with EMT on every row. Run only in the Docker image.
- `Time::Piece`: round trip equals the instant floored to the second on every row; the C library's
  `strftime('%G %V %u')` agrees with `week_year`, `iso_week` and `iso_weekday` on the 6086 rows with
  week-years 1000–9999.

SPEC §4 guard (`t/04-guards.t`): `Email::Valid->address` **accepts** `2026@346.534`, `2026@046.534` and
`2026@100.5` with its default settings. The test pins that as a known hazard, and asserts that
`looks_like_stamp` catches all three and that `-tldcheck => 1` rejects them.

`t/02-api.t` holds a regression test for each bug found in the 2026-12-10 pre-release review, each
confirmed to fail on the code before the fix: instants past the last supported week-year used to
construct and then die when stamped; `is($t, '2026@346.53400')` and `$t eq $string` used to die;
`format_duration` accepted `'0x10'`, `' 5'`, `"5\n"`, `'+5'` and `'1_000'`; the SYNOPSIS printed `.534`
for an instant that formats as `.533`.

## Not verified

- Perls older than 5.26. `Makefile.PL` declares 5.10 as the minimum and the code avoids newer syntax, but the
  official images for older perls can no longer be pulled, so this is a claim, not a test result. On such
  perls `JSON::PP` (tests) and `Math::BigInt` 1.999717 may have to come from CPAN.
- 32-bit perls: the module refuses to load without 64-bit integers; that refusal has not been exercised.
- Windows and macOS.
- `now()` is checked only against `time()` to within two seconds. Nothing in this distribution sets a clock.

## Deliberate limits

- Parsing returns the earliest nanosecond inside the written interval. The core is nanosecond resolution
  throughout; `Time::Piece` conversion is an adapter and floors to the second. Fractions of 12 or more digits
  are parsed with `Math::BigInt`.
- Week-years are limited to −999 999 999 … 999 999 999, so that all arithmetic stays inside 64-bit integers.
  The instant range is exactly those week-years: constructors and arithmetic die outside it.
- `parse_duration` always computes with `Math::BigInt` (and returns a native integer when the result fits 18 digits).
- `diff_ns` returns a native integer under about 290 years and a `Math::BigInt` beyond.
- String operators (`eq`, `cmp`) compare the five-digit stamps; `<=>` and `==` compare instants.
- Dates and durations in words are English only (the specification has no other language yet).
- Unit constants are integer nanoseconds (`CENTIDAY == 864_000_000_000`); there is no floating-point form.

## Packaging and licence

- Licence: MIT OR Apache-2.0, at the user's option. `LICENSE-MIT` and `LICENSE-APACHE` ship in the tarball;
  META.json says `"license": ["mit", "apache_2_0"]` (META.yml, spec 1.4, holds one value and says
  `open_source`); every module's POD has a COPYRIGHT AND LICENSE section.
- Version `0.1` (a decimal version; later releases 0.2, 0.11 …), the same in all three modules.
- The tarball ships a 3.85 MB copy of the vectors (`t/data/vectors.json`, about 430 KB compressed) so that
  CPAN Testers run the full conformance suite.
- `Time::EarthMetric` is free on CPAN (metacpan lookup 2026-12-10). Uploading needs the owner's PAUSE
  account; PAUSE assigns the namespace on first upload. The author field is "Earth Metric Time contributors".
