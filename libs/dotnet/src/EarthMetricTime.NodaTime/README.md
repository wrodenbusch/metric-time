# EarthMetricTime.NodaTime

[NodaTime](https://nodatime.org) adapters for Earth Metric Time (EMT), the decimal clock and calendar of
the [`EarthMetricTime`](https://www.nuget.org/packages/EarthMetricTime) package: `2026@346.534` is week-year 2026,
day 346, 53.4 % of the UTC day elapsed. Every conversion goes through the instant and is exact to the nanosecond.

## Install

Not yet published. Once it is on nuget.org this will be the command (it brings in `EarthMetricTime` too):

    dotnet add package EarthMetricTime.NodaTime

## Example

```csharp
using EarthMetricTime;
using EarthMetricTime.NodaTime;

EmtInstant t = SystemClock.Instance.GetCurrentInstant().ToEmt();
Console.WriteLine($"{t:S3} {t.ToWords()}");    // 2026@346.534 the 11th Thursday of Q4 2026
Instant back = t.ToInstant();                   // exact
```

| NodaTime | To EMT | From EMT |
|---|---|---|
| `Instant`, `ZonedDateTime`, `OffsetDateTime` | `ToEmt()` | `ToInstant()`, `ToZonedDateTimeUtc()` |
| `LocalDate` (read as a UTC day) | `ToEmtAtStartOfUtcDay()` | `ToUtcLocalDate()` |
| `Duration` | `ToEmtDuration()` | `ToNodaDuration()` |

Range: NodaTime covers Gregorian years −9998 to 9999. `EmtInstant` covers far more, so converting **to** NodaTime
throws `OverflowException` outside NodaTime's range; converting from it always succeeds.

`WeekYear` is the ISO 8601 week-numbering year, not the Gregorian year: 1 January 2027 is `2026@368`. Never copy it
into a `LocalDate` year; convert through the instant.

Licence: MIT OR Apache-2.0. Source, specification and issue tracker:
<https://github.com/wrodenbusch/metric-time> · <https://earthmetrictime.com>
