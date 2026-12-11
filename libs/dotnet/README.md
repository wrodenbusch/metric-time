# EarthMetricTime for .NET

Earth Metric Time (EMT) is one decimal clock and calendar for the whole Earth: `2026@346.534` is year 2026,
day 346, 53.4 % of the UTC day elapsed, everywhere at once. This package converts between .NET instants and
EMT, formats every written form of the specification and parses them strictly.

Targets `netstandard2.0` and `net8.0`. Version 0.1 implements SPEC 1.0 draft 7 of the specification at
<https://earthmetrictime.org>; the specification is still a draft and may change before 1.0.

## Install

Once the package is on nuget.org (it is not yet published), install it with:

    dotnet add package EarthMetricTime
    dotnet add package EarthMetricTime.NodaTime     # optional NodaTime adapters

## Example

```csharp
using EarthMetricTime;

EmtInstant t = DateTimeOffset.UtcNow.ToEmt();
Console.WriteLine(t);                    // 2026@346.53412   (stamp, 5 digits)
Console.WriteLine($"{t:S3} {t:T}");      // 2026@346.534 534emt
EmtInstant p = EmtInstant.Parse("2026@346.534");
Console.WriteLine($"{p.WeekdayName} · week {p.IsoWeek} · Q{p.QuarterNumber}");   // Thursday · week 50 · Q4
Console.WriteLine(p.ToWords());          // the 11th Thursday of Q4 2026
Console.WriteLine(p.ToWords(EmtWordsStyle.Moon));   // moon 13, day 11, 2026
EmtDuration wait = EmtDuration.Parse("2cd");        // two centidays = 28 min 48 s
Console.WriteLine(wait.ToWords());       // 2 centi
```

## `WeekYear` is not the Gregorian year

The year number is the ISO 8601 week-numbering year. It differs from the Gregorian year on a few days around
most New Years: 1 January 2027 is `2026@368`. There is therefore **no `Year` property**, only `WeekYear`, and
you must never copy `WeekYear` into a `DateTime` year or the reverse. Convert through the instant
(`ToDateTimeOffset()`, `ToEmt()`).

Days count from 0: a day number is a measurement. Weeks, weekdays and quarters are labels and are **shown**
counted from 1 (`IsoWeek` 1–53, `IsoWeekday` 1 = Monday, `QuarterNumber` 1–4, `WeekOfQuarter` 1–13), which is
what any display should use. The 0-based `Week`, `Weekday` (0 = Monday) and `Quarter` remain for arithmetic.

## What is in the box

`EmtInstant` is a readonly struct holding a Unix day and the nanoseconds of that day, so it is exact to the
nanosecond over week-years −999 999 999 … 999 999 999, far beyond `DateTimeOffset`. `default` is the Unix epoch.

| Fields | `WeekYear`, `Day`, `NanosecondOfDay`, `IsLeapWeek`, `IsLongYear`, `MjdDay`, `UnixDay`, `Milliday` |
|---|---|
| Display labels, 1-based | `IsoWeek`, `IsoWeekday`, `QuarterNumber`, `WeekOfQuarter`, `Moon`, `DayOfMoon` (the last four `null` in the leap week), `WeekdayName`, `Labels` |
| Arithmetic fields, 0-based | `Week`, `Weekday`, `Quarter` (4 in the leap week) |

| Written form | Format | Format string | Parse |
|---|---|---|---|
| Stamp `2026@346.53412` | `ToStamp(5)`, `ToString()` | `S`, `S3`, `G` | `Parse`, `TryParse` |
| Date `2026@346` | `ToDate()` | `D` | `Parse` |
| Time alone `534emt` | `ToTime(3)` | `T`, `T5` | `ParseTimeOfDay` (nanoseconds of day) |
| Clock face `.534` | `ToClock(3)` | `C` | never parsed |
| Short stamp `@346.534` | `ToShort(3)` | `X` | never parsed |
| Day count `mjd61384.53412` | `ToMjd(5)` | `M`, `M0` | `Parse` (also `MJD 61384.534`) |
| Restricted `2026emt346.534` | `ToRestricted(5)` | `R` | `Parse` |
| URL `2026%40346.534` | `ToUrl(5)` | `U` | `ParseUrl` |
| In words `the 11th Thursday of Q4 2026` | `ToWords(style)`, `EmtWords.Format` | | `EmtWords.Parse`, `ParseWords` |
| Duration in words `2 centi`, `2 centidays` | `EmtDuration.ToWords(style, unit, precision)` | | `EmtDuration.ParseWords` / `TryParseWords` |
| Duration `0.062d`, `2cd`, `1dd`, `62.5md`, `62500ud` | `EmtDuration.ToString(unit, precision)` | `d6`, `md1`, `ud0` | `EmtDuration.Parse` / `TryParse`, `ParseNanoseconds`, `ParseTimeSpan` |

Fractions are **truncated, never rounded**, up to 18 digits. Output and parsing ignore the current culture and
any `IFormatProvider`: the decimal marker is always `.` and digits are ASCII. Parsing is strict: the whole
string must match, the day must exist (`2025@364` is a `FormatException`), and a parsed value is the earliest
nanosecond inside the interval the text names (its start, for up to 11 digits). So `Parse(t.ToStamp(p)).ToStamp(p)`
always reproduces the text, and **14 or more digits carry the instant exactly**: `Parse(t.ToStamp(14)) == t`.
`EmtInstant.ParseDateTimeOffset(text)` applies the same rule at the 100 ns resolution of .NET ticks.

Arithmetic: `PlusDays`, `PlusWeeks`, `PlusNanoseconds`, `+`/`-` with `EmtDuration` or `TimeSpan`, instant
minus instant, and `PlusYears(n, YearOverflow.Clamp | Throw)`, which keeps the day number and clamps a
leap-week day to day 363 in a short year (or throws). There is no year-length duration. Arithmetic whose result
leaves the supported range always throws `OverflowException`.

## Dates in words and recurrences

For 2026@346, with exactly the specification's English wording, whatever the current culture:

| `EmtWordsStyle` | `t.ToWords(style)` |
|---|---|
| `Day` | `2026 day 346` |
| `Quarter` (default) | `the 11th Thursday of Q4 2026` |
| `Season` | `the 11th Thursday of Fall 2026` (Q1 Winter … Q4 Fall; casual use only) |
| `NthOfWeekYear` | `the 50th Thursday of 2026` |
| `Week` | `Thursday of week 50, 2026` |
| `Display` | `Thursday · week 50 · Q4` |
| `Moon` | `moon 13, day 11, 2026` |

Moons are an optional four-week label: 13 moons of 28 days, each beginning on a Monday (`Moon` 1–13, `DayOfMoon`
1–28). Quarters stay the primary division; moons and quarters never mix in one written date.

A leap-week day (364–370) belongs to no quarter and no moon: `leap Thursday 2026` (in the quarter, season and moon
styles), displayed `Thursday · leap week`.
`EmtWords.Parse(text)` returns `(WeekYear, Day)` and `EmtInstant.ParseWords(text)` the start of that day. Reading
is strict: exact casing and spacing, the right ordinal suffix (`11th`, never `11st`), at most 13 weeks in a
quarter, a day that exists; `Autumn` is read as well as `Fall`. Free-form language is not read.

Recurrences: `EmtCalendar.NthWeekdayOfQuarter(weekYear, quarterNumber, n, isoWeekday)` and
`EmtCalendar.NthWeekdayOfYear(weekYear, n, isoWeekday)` give a day number, with `n` negative counting from the end
(`-1` is the last); `t.NextQuarterly(3, 1)` is 00:00 UTC of the next "third Monday of the quarter" after `t`. Because
quarters are 13 whole weeks, such a day has the same number every year (014, 105, 196, 287).

## Adapters

Every adapter goes through the instant. .NET's own types count 100 ns ticks over Gregorian years 0001–9999,
so converting **to** them truncates toward minus infinity to the tick and throws `OverflowException`
outside that range; converting **from** them is exact.

| .NET type | To EMT | From EMT | Notes |
|---|---|---|---|
| `DateTimeOffset` | `ToEmt()`, `FromDateTimeOffset` | `ToDateTimeOffset()`, `TryToDateTimeOffset` | Offset discarded on the way in, zero on the way out. |
| `DateTime` | `ToEmt()`, `FromDateTime` | `ToDateTimeUtc()` | `Utc` as is; `Local` converted; **`Unspecified` throws**. `FromDateTimeAssumingUtc` to opt in. |
| `DateOnly`, `TimeOnly` (net8.0) | `ToEmt()`, `FromDateOnly(date[, time])` | `ToDateOnly()`, `ToTimeOnly()` | Read and written as the UTC day and UTC time of day. |
| `TimeSpan` | `ToEmtDuration()`, `EmtDuration.FromTimeSpan` | `EmtDuration.ToTimeSpan()`, `TimeOfDay` | To `TimeSpan` truncates toward zero to the tick. |
| Unix time | `FromUnixSeconds`, `FromUnixMilliseconds`, `FromUnixNanoseconds(long \| BigInteger)` | `ToUnixSeconds()`, `ToUnixMilliseconds()`, `UnixNanoseconds` (BigInteger), `ToUnixNanosecondsInt64()` | Floor, also before 1970. |
| MJD | `FromMjdDay` | `MjdDay`, `ToMjd()` | Never a `double` day count. |
| `TimeProvider` (net8.0) | `EmtInstant.GetNow(provider)`; `EmtInstant.Now` | | Reads the clock only. |
| `System.Text.Json` | `EmtInstantJsonConverter` (default), `EmtInstantUnixNanosecondsJsonConverter` | | See below. |
| NodaTime (`EarthMetricTime.NodaTime`) | `Instant`/`ZonedDateTime`/`OffsetDateTime.ToEmt()`, `LocalDate.ToEmtAtStartOfUtcDay()`, `Duration.ToEmtDuration()` | `ToInstant()`, `ToZonedDateTimeUtc()`, `ToUtcLocalDate()`, `ToNodaDuration()` | Exact to the nanosecond inside NodaTime's range. |

Also implemented: `IFormattable`, `IEquatable<T>`, `IComparable<T>`, comparison operators, and on net8.0
`ISpanFormattable` and `IParsable<EmtInstant>`.

### Durations

Units (SPEC §3b), as `long` nanoseconds in `EmtUnits`: `Day` (`d`, 24 h), `Deciday` (`dd`, "deci", 2 h 24 min),
`Centiday` (`cd`, "centi", 14 min 24 s), `Milliday` (`md`, "milli", 86.4 s), `Microday` (`ud`, "micro", 0.0864 s).
`EmtDuration.FromDecidays`/`FromCentidays` and the format strings `dd3`/`cd2` go with them; the default output
(`0.062d`) is unchanged. `ToWords()` writes "2 centi" (short; deci, centi, milli and micro have no plural) or
`ToWords(EmtDurationWordsStyle.Formal)` "2 centidays"; the singular only for exactly `1`/`-1`; with no unit given
it uses the largest unit the duration holds one whole of (30 minutes is "2 centi", 3 hours "1 deci").

`EmtDuration.Parse("62.5md")` reads `-?DIGITS[.DIGITS](d|dd|cd|md|ud|µd)` strictly: no whitespace, no `+`, no leading
zeros beyond a single `0`, at most 18 fraction digits and at most 30 integer digits (`EmtDuration.MaxIntegerDigits`,
a library limit far beyond any instant; it keeps parsing fast on hostile input), culture-independent. The result is exact signed
nanoseconds (`EmtDuration.Nanoseconds`, a `BigInteger`; also `ParseNanoseconds`) found by the same rule as for
instants, applied to the magnitude: the smallest magnitude inside the written interval, else truncated toward
zero. So `Parse(d.ToString(unit, p)).ToString(unit, p)` is always the same text, and 14 fraction digits of a day
(`d.ToString("d14", null)`) carry a nanosecond duration exactly. `ParseTimeSpan` applies the same rule at
`TimeSpan`'s 100 ns tick, from the written digits (smallest whole-tick magnitude inside the interval, else
truncated to the tick), and throws `OverflowException` beyond `TimeSpan`'s ±10 675 199 days; `TryParseTimeSpan`
returns false there. `ToTimeSpan()` on an existing duration is a conversion and simply truncates toward zero.
Formatting writes `ud`, never `µd`.

### Spoken English

`t.ToSpoken()` gives the time of day as it is said, `"five thirty-four E M T"` for `534emt`;
`EmtInstant.SpokenTime(millidays)` does the same for a number 0–999 and throws outside that range. English only,
independent of the current culture (`500` "five hundred", `505` "five oh five", `041` "zero forty-one").

### JSON

`EmtInstant` serialises as a JSON string holding a stamp with the full 18 fraction digits
(`"2026@346.534120000000000000"`) and reads a stamp, restricted form or day count of any length. **14 or more
digits are lossless** (`new EmtInstantJsonConverter(14)` is the shortest such form): the value read back equals the value written, to the nanosecond. A stamp with fewer digits is a
*reading*, not an encoding: `new EmtInstantJsonConverter(9)` writes a shorter string and reads back the start of
that 86.4 µs interval. `EmtInstantUnixNanosecondsJsonConverter` (a decimal string of Unix nanoseconds) is the
alternative when the consumer wants an integer. For machine logs keep an ISO 8601 timestamp and carry the stamp
as an additional field, as the specification recommends.

`EmtDuration` serialises as a lossless string of decimal days with 18 fraction digits
(`"0.062500000000000000d"`) through `EmtDurationJsonConverter`, and reads any written duration strictly.

On `netstandard2.0` the package depends on `System.Text.Json` 8.0.5 (which includes the fixes for CVE-2024-30105
and CVE-2024-43485); on `net8.0` it has no dependencies.

## A stamp looks like an e-mail address

`2026@346.534` has the shape `user@host`. Measured on .NET 8 (pinned by the test suite):

| Check | `2026@346.534`, `2026@046.534`, `2026@100.5` |
|---|---|
| `new EmailAddressAttribute().IsValid(s)` | **accepted (hazard)** |
| `MailAddress.TryCreate(s, out _)` | **accepted (hazard)** |
| `Uri.TryCreate(s, UriKind.Absolute, out _)`, `Uri.IsWellFormedUriString` | rejected |
| `Uri.CheckHostName(s)` | `Unknown` |
| `new Uri("http://2026@046.534/")` | user `2026` at host `38.0.2.22` |

So: never run a field that may hold a stamp through an e-mail validator, or screen it first with
`EmtInstant.LooksLikeStamp(s)`. Never put a stamp directly after `//` in a URL; use `ToUrl()` in the path or
query. Where `@` is forbidden use `ToRestricted()` and nothing else. In HTML and Markdown show stamps in
`<time>`/`<code>` so they are not auto-linked.

## Licence and source

MIT OR Apache-2.0, at your option; both texts ship inside the package. Source, issue tracker and build
instructions: <https://github.com/wrodenbusch/metric-time> (this package is `libs/dotnet`).
