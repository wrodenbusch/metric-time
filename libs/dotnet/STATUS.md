# Status — libs/dotnet

EarthMetricTime 0.1.0 for .NET implements SPEC 1.0 draft 7 and passes every section of the shared test vectors,
including decidays and centidays, durations in words, moons, dates in words and recurrences: 61 of 61 tests pass
against both the `net8.0` and the `netstandard2.0` build (the latter run on the .NET 8 runtime), on Linux x64 in the
`mcr.microsoft.com/dotnet/sdk:8.0` container (SDK 8.0.428, runtime 8.0.34), 2026-12-11.
Both packages pack and install from a local folder; neither is published to nuget.org yet. Nothing here has been
run on Windows, macOS, .NET Framework, Mono, Unity or Xamarin.

## What was compiled

- `src/EarthMetricTime` for `netstandard2.0` and `net8.0`: 0 errors, 0 warnings.
- `src/EarthMetricTime.NodaTime` (NodaTime 3.2.0) for `netstandard2.0` and `net8.0`: 0 errors, 0 warnings.
- `dotnet pack -c Release -p:ContinuousIntegrationBuild=true` (the dry run; nothing was pushed) produced
  `EarthMetricTime.0.1.0.nupkg`, `EarthMetricTime.NodaTime.0.1.0.nupkg` and a `.snupkg` symbol package for each.
  Each package holds `lib/net8.0/` and `lib/netstandard2.0/` (assembly and XML documentation), its own `README.md`
  (the NodaTime package has a short one of its own), `LICENSE-MIT` and `LICENSE-APACHE`. The nuspec carries
  `<license type="expression">MIT OR Apache-2.0</license>` and
  `<repository type="git" url="https://github.com/wrodenbusch/metric-time" commit="…">` (Source Link). Shared
  metadata lives in `Directory.Build.props`, so the two packages cannot drift apart. Not published.
- **Installed and used from the package** (`tests/package-smoke/run.sh`, in the SDK container): both `.nupkg` files are
  restored from a local folder source (nuget.org only for dependencies, a private package cache) into three fresh
  projects created under `/tmp`, outside the repository:
  - a `net8.0` console app with ordinary `PackageReference`s — runs, 15 asserted result lines (stamp, fields,
    Unix nanoseconds, the 1 January case, duration parse, JSON converter and its round trip, NodaTime both ways,
    spoken form, dates in words and the display line, reading words, the next quarterly date, duration JSON and its
    round trip, and the draft 7 durations in words, unit constant and moon line), and the loaded assemblies report `.NETCoreApp,Version=v8.0`, i.e. `lib/net8.0`;
  - a `netstandard2.0` class library holding that same code — NuGet resolves `lib/netstandard2.0/*.dll` for both
    packages (checked in `obj/project.assets.json`), it compiles warning-free, and the app above runs it;
  - a `net8.0` console app forced onto the packages' `lib/netstandard2.0` assemblies — same 15 lines, and the loaded
    assemblies report `.NETStandard,Version=v2.0`. So the packaged netstandard2.0 build has been executed, on the
    .NET 8 runtime only (still never on .NET Framework).
  - in NuGet's extracted copy of each package: both licence files, the README, the licence expression and the
    repository URL are present, and the `.snupkg` files exist. Result: `PACKAGE SMOKE TEST PASSED`.

## What was run

`dotnet test` (Debug and Release): two xUnit projects, the same 61 tests each, **61 passed, 0 failed, 0 skipped** in
both (spec draft 7; `spec_version` `1.0-draft7` is asserted). Build: 0 warnings, 0 errors.

- `tests/EarthMetricTime.Tests` runs against the `net8.0` build of both libraries.
- `tests/EarthMetricTime.NetStandard20.Tests` compiles the same test sources and runs them on the .NET 8 runtime
  against the **`netstandard2.0` build** of both libraries (a test asserts the loaded assemblies' target
  framework). So the netstandard2.0 code has been executed, but only on .NET 8; never on .NET Framework 4.x.
  The net8.0-only API (`DateOnly`, `TimeOnly`, `TimeProvider`, `ISpanFormattable`, `IParsable<T>`) is tested in
  the first project only.

Both load the whole of `vectors/vectors.json` from the repository root. Counts, printed by the tests:

| Section | Rows | Result |
|---|---|---|
| `instants` | 6576 of 6576, **0 skipped** | every field and all 14 formatted strings match; reverse conversion and `parse(format(t,p)) ≤ t < … + 10^-p day` checked on every row |
| `parse_ok` | 29 | pass |
| `parse_bad` | 41 | all rejected (`TryParse` false, `Parse` throws `FormatException`), also under 8 non-invariant cultures |
| `parse_url_ok` | 3 | pass |
| `time_ok` / `time_bad` | 9 / 17 | pass / all rejected |
| `years` | 863 | pass |
| `plus_years` | 9 | pass in clamp mode; throw mode throws exactly on the clamped rows |
| `durations` | 9 | pass (5 formats each) |
| `spoken` (draft 4) | 1000 of 1000 | `EmtInstant.SpokenTime(millidays)` equals `text`; `ToSpoken()` equals it at the first and last nanosecond of that milliday; run under the `tr-TR` culture; every value 0–999 is covered |
| `duration_roundtrip` (draft 5) | 200 of 200 (× 5 forms = 1000 checks) | `d18`, `d14`, `md15`, `ud12`, `d6` each format from `ns` to the given text, parse to `parsed_*` (the first four equal `ns`), and `format(parse(s)) == s`; `ParseTimeSpan`/`TryParseTimeSpan` on all 1000 against an expected tick count the test derives from the written digits |
| `duration_ok` (draft 3, 7) | 27 of 27 | `Parse`, `TryParse`, `ParseNanoseconds`, `TryParseNanoseconds` equal `ns` exactly (BigInteger); 26 rows also through `ParseTimeSpan`/`TryParseTimeSpan`; the one row `TimeSpan` cannot hold, `123456789.123456789d`, is asserted to throw `OverflowException` |
| `duration_bad` (draft 3, 7) | 26 | all rejected by every `TryParse*` (false) and `Parse*` (`FormatException`), also under 5 cultures |
| `words` (draft 6) | 377 of 377 (8 leap-week rows) | all six labels; all six styles written by `EmtWords.Format` and `ToWords` equal the row; the five dated styles read back by `EmtWords.Parse`/`TryParse` to the same day and by `ParseWords` to its start; the `Fall` rows also read with `Autumn`; the display line is never read; run under `ar-SA` |
| `words_bad` (draft 6) | 17 | all rejected (`TryParse` false, `Parse` throws `FormatException`) |
| `recur_quarter` / `recur_year` (draft 6) | 60 / 25 | `EmtCalendar.NthWeekdayOfQuarter` / `NthWeekdayOfYear` equal `day` |
| `next_quarterly` (draft 6) | 60 | `NextQuarterly(n, isoWeekday)` equals `next_unix_ns`, is later than the input and at 00:00 |
| `units` (draft 7) | 5 | `EmtUnits.Day`…`Microday` equal `ns`; symbol and `Parse("1" + symbol)` agree |
| `duration_units` (draft 7) | 52 (× 6 forms = 312 checks) | `dd0`, `dd3`, `dd13`, `cd0`, `cd2`, `cd12` formatted by `ToString(unit, p)` and by format string; parse to `parsed_*`; re-format to the same text |
| `duration_words` (draft 7) | 50 | `auto_short`/`auto_formal` and short and formal in `cd0`, `cd2`, `dd1`, `d3`, `md0`, `ud0` equal `ToWords`; each read back by `ParseWords` to the value `Parse` gives the same number and re-written identically; run under `de-DE` |
| `duration_words_ok` / `duration_words_bad` (draft 7) | 19 / 24 | `ParseWords` equals `ns` / all rejected |
| `moons` (draft 7) | 377 (8 leap-week rows) | `Moon`, `DayOfMoon` (null in the leap week) from `EmtWords.Labels` and from an instant; the `Moon` style written and read back |
| `moons_bad` (draft 7) | 14 | all rejected |
| `roundtrip` (draft 2) | 407 of 407, **0 skipped** | at 12, 14 and 18 digits: `ToStamp`/`ToMjd` equal `stampN`/`mjdN`; `Parse` of the stamp, MJD, restricted and URL forms equals `parsedN`; `format(parse(s), p) == s`; `time18` formats and parses to the row's nanosecond of day |

Draft 2 parse rule (earliest representable instant inside the written interval, else the floor of its start),
beyond the `roundtrip` section: on all 6576 `instants` rows `Parse(ToStamp(p)) == t` for p = 14, 15, 18 (stamp,
restricted and MJD forms), `ParseTimeOfDay(ToTime(14 | 18))` is exact, and `format(parse(s), p) == s` holds for
every p from 0 to 18 (stamp and MJD) and 3 to 18 (time alone).

### How the 100 ns tick is handled

The core type is not built on ticks: it stores a Unix day and nanoseconds of the day, so all 6576 rows are
tested exactly, including the 1279 whose `unix_ns` overflows 64 bits. The BCL adapters were then tested on
every row:

| `DateTimeOffset` / `DateTime` (/ `DateOnly`, `TimeOnly` on net8.0) | Rows |
|---|---|
| in range and a whole number of ticks: exact round trip | 2675 |
| in range, not a whole tick: `ToDateTimeOffset()` equals floor(ns/100) computed independently; coming back is earlier by < 100 ns; date fields and `stamp3` unchanged | 3534 |
| outside Gregorian years 0001–9999: `OverflowException` asserted | 367 |

**Parsing at tick resolution.** `Parse` works in nanoseconds and `ToDateTimeOffset()` truncates: that is an
adapter, not a parse, and is unchanged. `EmtInstant.ParseDateTimeOffset` / `TryParseDateTimeOffset` parse text
straight to a `DateTimeOffset` and apply the draft 2 rule at 100 ns, computed from the written digits: the
earliest tick inside the written interval, or the floor of its start when the interval holds no tick. Tested on
the `roundtrip` section: **383 rows in range, 24 outside `DateTimeOffset`'s range (not testable through it)**. The
expected tick is derived in the test from each row's exact `unix_ns` with that rule (the same derivation at 1 ns
reproduces the vector's `parsedN`, which the test also asserts), for the stamp, MJD and restricted forms at 12, 14
and 18 digits. In 228 of those strings the result differs from truncating the nanosecond parse, so the distinction
is real; 405 of the 12-digit strings name an interval with no tick in it and take the floor branch. Also on all
6209 in-range `instants` rows a whole-tick instant written with 14 or 18 digits (stamp or MJD) parses back to the
identical `DateTimeOffset`, and a 12-digit stamp re-reads to a tick that prints the same text.

On the 6209 in-range rows `WeekYear`, `IsoWeek`, weekday and long-year also agree with the BCL's own
`System.Globalization.ISOWeek`, an independent oracle.

NodaTime (nanosecond resolution): 6384 rows round-trip exactly and agree with `WeekYearRules.Iso`; 192 rows are
outside NodaTime's range and `OverflowException` is asserted.

`System.Text.Json`: the default converter now writes the **18-digit stamp, which is lossless** (14 or more
digits carry a nanosecond exactly); it and the 14-digit and Unix-nanosecond converters round-trip all 6576
rows exactly. A converter explicitly constructed with 9 digits writes a reading: 3813 rows come back early (by
less than 86 400 ns, never late), and its output is still read by the default converter. The default was 9 digits
under draft 1 and 14 under draft 2; stamps of every length are still accepted on read.

### SPEC §4 guards

Tested and pinned: `EmailAddressAttribute` and `MailAddress.TryCreate` **accept** `2026@346.534`,
`2026@046.534` and `2026@100.5`. That is the BCL's behaviour, not something this package can change; the README
documents it and `EmtInstant.LooksLikeStamp` is provided to screen stamps out. `Uri.TryCreate(Absolute)`,
`Uri.IsWellFormedUriString` and `Uri.CheckHostName` reject them. `new Uri("http://2026@046.534/")` gives user
`2026`, host `38.0.2.22`, as the specification warns.

Reflection tests assert that no public member is named `Year` and that no public method takes or returns
`double`, `float`, `decimal` or `Half`.

## Not done / not verified

- Duration parsing (drafts 3 and 5): the result is the smallest magnitude inside the written interval, else
  truncated toward zero, so a formatted duration re-formats to the same text and 14 fraction digits of a day are
  lossless (asserted on the `durations` rows at 7 precisions × 3 units as well as on `duration_roundtrip`).
  `TimeSpan` holds at most ±10 675 199 days at 100 ns: `ParseTimeSpan` applies the rule at the tick, from the
  written digits, and cannot hold one `duration_ok` row (above); the `BigInteger` API holds all of them. On the
  1000 `duration_roundtrip` strings the tick rule happens to give the same result as truncating the nanosecond
  value, so the cases where the two differ (`0.0000011ud` is 1 tick, not 0) are covered only by hand-written
  assertions. `µd` is read but never written.
- Durations parse with at most 30 integer digits (`EmtDuration.MaxIntegerDigits`, about 10^30 days); longer input is
  rejected before `BigInteger.Parse`, whose cost is super-linear (the pre-release review measured 2.3 s for a
  million digits). A test asserts that a million-digit duration is rejected in under 0.5 s.
- `EmtDuration` serialises to JSON through `EmtDurationJsonConverter` as an 18-digit decimal-day string. Before this
  converter it serialised field by field and read back as **zero** without an error; a regression test round-trips
  all 200 `duration_roundtrip` values (and their negatives), alone and inside a record.
- Arithmetic that leaves the supported range (`Plus*`, `Minus`, `+`, `-`, `PlusYears`, `NextQuarterly`) throws
  `OverflowException` and nothing else; tested at both ends of the range.
- Dates in words are English only. `EmtWordsStyle.NthOfWeekYear` is the reference's `year` style, renamed because
  no public member may be called plain `Year`.
- The spoken form is English only; there is no parser for spoken text.
- No `TypeConverter`, no Newtonsoft.Json converter, no EF Core value converter, no `ISpanParsable<T>`,
  no `IUtf8SpanFormattable`.
- `ISpanFormattable.TryFormat` allocates a string internally; correctness tested, performance not measured.
- `DateTime` of kind `Local` is converted with `ToUniversalTime()`; tested only in the container's time zone (UTC).
- The supported range is week-years ±999 999 999; larger years, which the reference accepts, are rejected.
- `EmtInstant.Now` reads the system clock; nothing in this package sets a clock.
- Licence: MIT OR Apache-2.0 (`PackageLicenseExpression`), both texts packed into both packages.
- Owner steps before publishing: a nuget.org account and API key, the first `dotnet nuget push` of both `.nupkg`
  and `.snupkg` files, and optionally reserving the `EarthMetricTime` ID prefix on nuget.org. There is no package
  icon. The packages are not author-signed (nuget.org repository-signs them).
- `EarthMetricTime.sln` was generated by `dotnet new sln` and lists all four projects.

## Reproduce

    cd libs/dotnet
    docker run --rm -e DOTNET_CLI_TELEMETRY_OPTOUT=1 -v "$PWD/../..":/w -w /w/libs/dotnet \
      mcr.microsoft.com/dotnet/sdk:8.0 dotnet test --logger "console;verbosity=detailed"

Package dry run and install test: `tests/package-smoke/run.sh`.

The repository root must be mounted, because the tests read `vectors/vectors.json`. In this image the SDK
fails at start-up (`NuGet-Migrations` mutex) when run with `-u <arbitrary uid>`, so the command above runs as
the container's default user; `bin/` and `obj/` are then owned by root unless you `chown` them afterwards.
