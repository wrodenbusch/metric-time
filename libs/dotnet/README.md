# EarthMetricTime for .NET

Earth Metric Time (EMT) is one decimal clock and calendar for the whole Earth: `2026@346.534` is year 2026,
day 346, 53.4 % of the UTC day elapsed, everywhere at once. This package converts between .NET instants and
EMT, formats every written form of the specification and parses them strictly.

Targets `netstandard2.0` and `net8.0`. Specification: <https://earthmetrictime.com>.

## Install

    dotnet add package EarthMetricTime
    dotnet add package EarthMetricTime.NodaTime     # optional NodaTime adapters

(Not yet published to nuget.org; build with `dotnet pack` from this directory.)

## Example

```csharp
using EarthMetricTime;

EmtInstant t = DateTimeOffset.UtcNow.ToEmt();
Console.WriteLine(t);                    // 2026@346.53412   (stamp, 5 digits)
Console.WriteLine($"{t:S3} {t:T}");      // 2026@346.534 534emt
EmtInstant p = EmtInstant.Parse("2026@346.534");
Console.WriteLine((p.WeekYear, p.Day, p.Weekday, p.Week, p.Quarter));   // (2026, 346, 3, 49, 3)
```

## `WeekYear` is not the Gregorian year

The year number is the ISO 8601 week-numbering year. It differs from the Gregorian year on a few days around
most New Years: 1 January 2027 is `2026@368`. There is therefore **no `Year` property**, only `WeekYear`, and
you must never copy `WeekYear` into a `DateTime` year or the reverse. Convert through the instant
(`ToDateTimeOffset()`, `ToEmt()`). Days, weeks, weekdays (0 = Monday) and quarters count from 0.

## What is in the box

`EmtInstant` is a readonly struct holding a Unix day and the nanoseconds of that day, so it is exact to the
nanosecond over week-years −999 999 999 … 999 999 999, far beyond `DateTimeOffset`. `default` is the Unix epoch.

| Fields | `WeekYear`, `Day`, `NanosecondOfDay`, `Weekday`, `IsoWeekday`, `Week`, `IsoWeek`, `Quarter`, `IsLeapWeek`, `IsLongYear`, `MjdDay`, `UnixDay`, `Milliday` |
|---|---|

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
| Duration `0.062d`, `62.5md`, `62500ud` | `EmtDuration.ToString(unit, precision)` | `d6`, `md1`, `ud0` | `EmtDuration.Parse` / `TryParse`, `ParseNanoseconds`, `ParseTimeSpan` |

Fractions are **truncated, never rounded**, up to 18 digits. Output and parsing ignore the current culture and
any `IFormatProvider`: the decimal marker is always `.` and digits are ASCII. Parsing is strict: the whole
string must match, the day must exist (`2025@364` is a `FormatException`), and a parsed value is the earliest
nanosecond inside the interval the text names (its start, for up to 11 digits). So `Parse(t.ToStamp(p)).ToStamp(p)`
always reproduces the text, and **14 or more digits carry the instant exactly**: `Parse(t.ToStamp(14)) == t`.
`EmtInstant.ParseDateTimeOffset(text)` applies the same rule at the 100 ns resolution of .NET ticks.

Arithmetic: `PlusDays`, `PlusWeeks`, `PlusNanoseconds`, `+`/`-` with `EmtDuration` or `TimeSpan`, instant
minus instant, and `PlusYears(n, YearOverflow.Clamp | Throw)`, which keeps the day number and clamps a
leap-week day to day 363 in a short year (or throws). There is no year-length duration.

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

`EmtDuration.Parse("62.5md")` reads `-?DIGITS[.DIGITS](d|md|ud|µd)` strictly: no whitespace, no `+`, no leading
zeros beyond a single `0`, at most 18 fraction digits, culture-independent. The result is exact signed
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

## Build and test

    docker run --rm -v "$PWD/../..":/w -w /w/libs/dotnet mcr.microsoft.com/dotnet/sdk:8.0 dotnet test

The tests read the whole of `vectors/vectors.json` from the repository root. See `STATUS.md` for exactly what
has been run.
