# Earth Metric Time for Kotlin

Earth Metric Time (EMT) writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is year 2026, day 346, 53.4 % of the UTC day elapsed. This library converts between
instants and EMT, and formats and parses every written form in the specification, with exact integer
arithmetic and no floating point.

Specification: `SPEC.md` at the repository root. Project: https://earthmetrictime.com

## Install

Not published to any repository yet. Use it from source as a Gradle included build:

```kotlin
// settings.gradle.kts
includeBuild("path/to/libs/kotlin")

// build.gradle.kts
dependencies {
    implementation("com.earthmetrictime:emt:0.1.0")
    implementation("com.earthmetrictime:emt-kotlinx-datetime:0.1.0")   // only if you use kotlinx-datetime
}
```

Kotlin 2.5, Kotlin Multiplatform with all logic in `commonMain`. Two targets are built and pass the
shared vectors: the JVM (17 bytecode; works on Android from API 26) and JavaScript (Node.js). The
`java.time` adapters are JVM-only; the `kotlinx-datetime` module is JVM-only for now.

## Example

```kotlin
val t = EmtInstant.now()
println(t.formatStamp(3))        // 2026@346.534
println(t.formatTime())          // 534emt
println("${t.weekYear} day ${t.day}, weekday ${t.weekday}, week ${t.week}, quarter ${t.quarter}")
val parsed = EmtInstant.parse("2026@346.534")          // strict; start of the interval it names
println(parsed.plusDays(7).plusMillidays(250).formatStamp(3))   // 2026@353.784
```

## Written forms

| Form | Format | Parse |
|---|---|---|
| Stamp `2026@346.53412` | `formatStamp(precision = 5)` | `EmtInstant.parse` |
| Date `2026@346` | `formatDate()` | `EmtInstant.parse` |
| Time alone `534emt` | `formatTime(precision = 3)`, `EmtInstant.formatTimeOfDay(ns)` | `EmtInstant.parseTimeOfDay` → nanoseconds of day |
| Clock face `.534` | `formatClock(precision = 3)` | never parsed |
| Short stamp `@346.534` | `formatShort(precision = 3)` | never parsed |
| Day count `mjd61384.534` | `formatMjd(precision = 5)` | `EmtInstant.parse` |
| Restricted `2026emt346.534` | `formatRestricted(precision = 5)` | `EmtInstant.parse` |
| URL `2026%40346.534` | `formatUrl(precision = 5)` | `EmtInstant.parseUrl` |
| Duration `62.5md` | `EmtDuration.format(ns, EmtUnit.MILLIDAY, 1)`, `Duration.toEmtString()` | `EmtDuration.parse` → `EmtSpan` (`toNanos()`, `toDuration()`) |
| Spoken "five thirty-four E M T" | `spokenTime()`, `EmtInstant.spokenTime(millidays)` | — |

Fractions are truncated, never rounded. A written value names an interval, and parsing returns the
earliest nanosecond inside it, so `parse(s)` formats back to `s`, and 14 or more fraction digits carry
a nanosecond exactly; a stamp with fewer digits is a reading, not a lossless encoding. Parsing is strict and throws `EmtFormatException` or
`EmtRangeException` (both `IllegalArgumentException`); `parseOrNull` variants return null.

Arithmetic: `plusDays`, `plusWeeks`, `plusMillidays`, `plusNanos`, `plus(Duration)`,
`plusYears(n, YearOverflow.CLAMP | THROW)`, `nanosUntil`, `daysUntil`, `truncatedTo(precision)`,
`nextReadingChange(precision)` (when a clock showing that many digits must next change).

## Adapters

Every adapter goes through the instant; no year number is ever copied.

| Library | To EMT | From EMT | Module |
|---|---|---|---|
| `kotlin.time.Instant` (stdlib) | `instant.toEmtInstant()` | `emt.toKotlinInstant()` | `emt` |
| `kotlin.time.Duration` | `emt + duration`, `duration.toEmtString()` | — | `emt` |
| `java.time.Instant` | `instant.toEmtInstant()` | `emt.toJavaInstant()` | `emt` (JVM) |
| `java.time.ZonedDateTime` / `OffsetDateTime` | `zdt.toEmtInstant()` | `emt.atZone(zone)` | `emt` (JVM) |
| `java.time.Clock` | `clock.emtInstant()` | — | `emt` (JVM) |
| `java.time.Duration` | `emt + duration`, `d.toEmtString()` | `a.durationUntil(b)` | `emt` (JVM) |
| `kotlinx.datetime.LocalDateTime` + `TimeZone` | `ldt.toEmtInstant(tz)` | `emt.toLocalDateTime(tz)` | `emt-kotlinx-datetime` |
| `kotlinx.datetime.LocalDate` | `date.atStartOfDayInEmt(tz)` | `emt.toUtcLocalDate()` | `emt-kotlinx-datetime` |

kotlinx-datetime 0.7+ uses `kotlin.time.Instant` as its instant type, so that adapter covers it.

## The year is `weekYear`, not the calendar year

The EMT year is the ISO 8601 week-numbering year. It differs from the Gregorian year on a few days
around most New Years: 1 January 2027 is `2026@368`. There is deliberately no property called `year`;
it is `weekYear`. Never build an EMT date by copying a Gregorian year number, and never the reverse —
convert through the instant (`toJavaInstant()`, `atZone(...)`). Days, weeks, weekdays (0 = Monday) and
quarters all count from 0.

## Range

`EmtInstant` holds a whole day count plus nanoseconds of the day, so it is exact far beyond the
1677–2262 span of 64-bit nanoseconds (week-years to ±999 999 999). `toUnixNanos()` throws outside the
64-bit span; `toUnixNanosString()` always works.
