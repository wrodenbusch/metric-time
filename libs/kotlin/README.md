# Earth Metric Time for Kotlin

Earth Metric Time (EMT) writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is year 2026, day 346, 53.4 % of the UTC day elapsed. This library converts between
instants and EMT, and formats and parses every written form in the specification, with exact integer
arithmetic and no floating point.

Specification: `SPEC.md` at the repository root. Project: https://earthmetrictime.org

## Install

**Not yet published.** Version 0.1.0 is prepared for Maven Central; once it is published, this will work:

```kotlin
// build.gradle.kts — once published to Maven Central (not yet)
dependencies {
    implementation("org.earthmetrictime:emt:0.1.0")
    implementation("org.earthmetrictime:emt-kotlinx-datetime:0.1.0")   // only if you use kotlinx-datetime
}
```

Maven (not Gradle) users depend on the JVM artifact directly, because the root `emt` artifact resolves
only through Gradle module metadata:

```xml
<!-- once published to Maven Central (not yet) -->
<dependency>
  <groupId>org.earthmetrictime</groupId>
  <artifactId>emt-jvm</artifactId>
  <version>0.1.0</version>
</dependency>
```

Until then, use it from source as a Gradle included build: `includeBuild("path/to/libs/kotlin")` in
`settings.gradle.kts`, with the same `implementation(...)` lines.

Requires **Kotlin 2.4 or later** in the consuming project (the library depends on kotlin-stdlib 2.5.0;
a Kotlin 2.3 compiler refuses it — checked). Kotlin Multiplatform with all logic in `commonMain`. Two
targets are built and pass the shared vectors: the JVM (17 bytecode; works on Android from API 26) and
JavaScript (Node.js). The `java.time` adapters are JVM-only; the `kotlinx-datetime` module is JVM-only
for now. From Java, the factories are static (`EmtInstant.parse(...)`); the Java library in
`libs/java` is the more natural choice for Java code.

## Example

```kotlin
import org.earthmetrictime.*

val t = EmtInstant.parse("2026@346.534")                 // strict; start of the interval it names
println(t.formatTime())                                  // 534emt
println(t.words(WordsStyle.DISPLAY))                     // Thursday · week 50 · Q4
println(t.words())                                       // the 11th Thursday of Q4 2026
println(t.words(WordsStyle.MOON))                        // moon 13, day 11, 2026
println(EmtDuration.words(30 * 60_000_000_000L))         // 2 centi  (half an hour)
println(EmtDuration.parse("2cd").toNanos() == 2 * EmtDuration.CENTIDAY) // true
println(t.plusDays(7).plusMillidays(250).formatStamp(3)) // 2026@353.784
println(EmtInstant.now().formatStamp(3))                 // the current stamp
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
| Duration `2cd`, `62.5md` | `EmtDuration.format(ns, EmtUnit.CENTIDAY, 0)`, `Duration.toEmtString()` | `EmtDuration.parse` → `EmtSpan` (`toNanos()`, `toDuration()`) |
| Duration in words "2 centi", "2 centidays" | `EmtDuration.words(ns, unit, style, precision)`, `EmtSpan.words(...)` | `EmtDuration.parseWords` → `EmtSpan` |
| Spoken "five thirty-four E M T" | `spokenTime()`, `EmtInstant.spokenTime(millidays)` | — |
| In words "the 11th Thursday of Q4 2026" | `words(style)`, `EmtWords.format(weekYear, day, style)` | `EmtInstant.parseWords`, `EmtWords.parse` → start of that day |

## Units of duration (SPEC §3b)

| `EmtUnit` | Symbol | Constant (ns) | Formal / everyday name | In old units |
|---|---|---|---|---|
| `DAY` | `d` | `EmtDuration.DAY` = 86 400 000 000 000 | day / day | 24 h |
| `DECIDAY` | `dd` | `EmtDuration.DECIDAY` = 8 640 000 000 000 | deciday / deci | 2 h 24 min |
| `CENTIDAY` | `cd` | `EmtDuration.CENTIDAY` = 864 000 000 000 | centiday / centi | 14 min 24 s |
| `MILLIDAY` | `md` | `EmtDuration.MILLIDAY` = 86 400 000 000 | milliday / milli | 86.4 s |
| `MICRODAY` | `ud` (`µd` read too) | `EmtDuration.MICRODAY` = 86 400 000 | microday / micro | 0.0864 s |

Each `EmtUnit` also has `nanos` and `duration` (a `kotlin.time.Duration`). Read a clock digit by digit:
`.534` is 5 deci, 3 centi, 4 milli. `EmtDuration.words` writes the number exactly as `format` does,
then the name: `SHORT` (default) has no plural except days ("1 centi", "2 centi", "3 days"); `FORMAL`
does ("2 centidays"); the singular is used only for exactly `1`/`-1` ("1.0 days"). With no unit it
picks the largest unit holding one whole: 30 minutes is "2 centi", 3 hours "1 deci", 36 hours "1 day".
The default `format` output (days, 3 digits) is unchanged.

## Weeks, quarters, moons and dates in words (SPEC §3a)

Day numbers count from 0 (they measure days elapsed). Weeks, weekdays and quarters are *labels*, and
for display they count from 1, as on every calendar. The 0-based `week`, `weekday` and `quarter`
fields stay for arithmetic; show people these:

| Property | 2026@346 | Leap week (2026@367) |
|---|---|---|
| `isoWeek` (1–53, the ISO week number) | 50 | 53 |
| `isoWeekday` (1 = Monday … 7 = Sunday) | 4 | 4 |
| `quarterNumber` (1–4) | 4 | `null` |
| `weekOfQuarter` (1–13) | 11 | `null` |
| `weekdayName` | Thursday | Thursday |
| `isLeapWeek` | false | true |
| `moon` (1–13, four-week moons, optional) | 13 | `null` |
| `dayOfMoon` (1–28) | 11 | `null` |

`labels()` returns them together as an `EmtLabels`. `words(style)` writes, with the reference's
exact English wording:

| `WordsStyle` | 2026@346 | 2026@367 |
|---|---|---|
| `DAY` | 2026 day 346 | 2026 day 367 |
| `QUARTER` (default) | the 11th Thursday of Q4 2026 | leap Thursday 2026 |
| `SEASON` (casual) | the 11th Thursday of Fall 2026 | leap Thursday 2026 |
| `YEAR` | the 50th Thursday of 2026 | the 53rd Thursday of 2026 |
| `WEEK` | Thursday of week 50, 2026 | Thursday of week 53, 2026 |
| `DISPLAY` | Thursday · week 50 · Q4 | Thursday · leap week |
| `MOON` | moon 13, day 11, 2026 | leap Thursday 2026 |

Moons are an optional month-sized label: 13 moons of 28 days, each beginning on a Monday; quarters
stay the primary division, and the two never mix in one written date.

`EmtWords.parse` reads every form except `DISPLAY` strictly (exact casing and spacing, the right
ordinal suffix; "Autumn" is accepted for "Fall") and rejects anything else. Season names are
northern-hemisphere names for quarters, not astronomical seasons; use Q1–Q4 in software.

Recurrences: `EmtCalendar.nthWeekdayOfQuarter(weekYear, quarterNumber, n, isoWeekday)` (n = 1…13, or
−1…−13 from the end), `EmtCalendar.nthWeekdayOfYear(weekYear, n, isoWeekday)`, and
`t.nextQuarterly(n, isoWeekday)` — the start of the next such day strictly after `t`. "Every third
Monday of the quarter" is days 014, 105, 196 and 287 in every week-year.

Fractions are truncated, never rounded. A written value names an interval, and parsing returns the
earliest nanosecond inside it, so `parse(s)` formats back to `s`, and 14 or more fraction digits carry
a nanosecond exactly; a stamp with fewer digits is a reading, not a lossless encoding. Parsing is strict and throws `EmtFormatException` or
`EmtRangeException` (both `IllegalArgumentException`); `parseOrNull` variants return null.

Arithmetic: `plusDays`, `plusWeeks`, `plusMillidays`, `plusNanos`, `plus(Duration)`,
`plusYears(n, YearOverflow.CLAMP | THROW)`, `nanosUntil`, `daysUntil`, `truncatedTo(precision)`,
`nextReadingChange(precision)` (when a clock showing that many digits must next change), and
`b - a` (a `kotlin.time.Duration`). `toString()` is the 14-digit stamp, which is lossless.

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
convert through the instant (`toJavaInstant()`, `atZone(...)`). Days always count from 0; the
`week`, `weekday` (0 = Monday) and `quarter` fields count from 0 for arithmetic, and the display
labels above count from 1.

## Range

`EmtInstant` holds a whole day count plus nanoseconds of the day, so it is exact far beyond the
1677–2262 span of 64-bit nanoseconds: week-years −999 999 999 to 999 999 999, so every instant it
accepts formats as a stamp that parses back. `toUnixNanos()` throws outside the 64-bit span;
`toUnixNanosString()` always works. `java.time.Instant.MAX`/`MIN` lie just outside (week-year 10⁹)
and are rejected with `EmtRangeException`.

## License

MIT OR Apache-2.0, at your option (`LICENSE-MIT`, `LICENSE-APACHE`; both texts are also inside the
published jars).
