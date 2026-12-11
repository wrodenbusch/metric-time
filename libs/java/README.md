# Earth Metric Time for Java

Earth Metric Time (EMT) writes any instant as plain decimal numbers that read the same everywhere on
Earth: a year, a day number and the fraction of the UTC day elapsed, as in `2026@346.534`. This library
is an immutable `EmtInstant` that wraps `java.time.Instant` exactly, with every written form of the
[specification](../../SPEC.md) and strict parsing. Java 8 or later, no dependencies.

## Install

**Not yet published.** Once version 0.1.0 is on Maven Central, this will work:

```xml
<dependency>
  <groupId>org.earthmetrictime</groupId>
  <artifactId>emt</artifactId>
  <version>0.1.0</version>
</dependency>
```

(Gradle: `implementation("org.earthmetrictime:emt:0.1.0")`.) Until then, run `mvn install` in this
directory to put 0.1.0 in your local Maven repository, and the same dependency resolves from there.

Optional modules, same group and version: `emt-jackson` (Jackson 2.x), `emt-jackson3` (Jackson 3.x,
`tools.jackson`; needs Java 17) and `emt-joda` (Joda-Time).

## Example

```java
EmtInstant t = EmtInstant.now();                       // or EmtInstant.of(instant)
String stamp = t.formatStamp(3);                       // "2026@346.534"
String time  = t.formatTime();                         // "534emt"
EmtInstant p = EmtInstant.parse("2026@346.534");       // start of that milliday; strict
Instant back = p.plusDays(7).toInstant();              // plain java.time from here on
String label = p.toWords(EmtWords.Style.DISPLAY);      // "Thursday · week 50 · Q4"
String moon  = p.toWords(EmtWords.Style.MOON);         // "moon 13, day 11, 2026"
Duration two = EmtDuration.parse("2cd");               // 2 centidays = 28 min 48 s
String said  = EmtDuration.formatWords(two);           // "2 centi" ("2 centidays" with WordStyle.FORMAL)
```

## `getWeekYear()`, not `getYear()`

The year in a stamp is the **ISO 8601 week-numbering year**, not the Gregorian year. They differ on a
few days around most New Years: 1 January 2027 is `2026@368`. So there is no `getYear()` anywhere in
this API, only `getWeekYear()`, and `EmtInstant` deliberately does not answer `ChronoField.YEAR`.
Never build a `LocalDate` from the week-year number; convert through the instant
(`toInstant()`, `toUtcLocalDate()`).

The day number counts from 0: it measures days elapsed. Weeks, weekdays and quarters are labels and,
for display, count from 1 like every calendar's labels: 2026@346 is "Thursday · week 50 · Q4".

## Fields

For arithmetic (counted from 0): `getWeekYear()`, `getDay()`, `getNsOfDay()`, `getWeekday()` (0 = Monday),
`getWeek()`, `getQuarter()` (4 = the leap week), `isLeapWeek()`, `isLongYear()`, `getMjdDay()`, plus
`getYearLength()`, `getUnixDay()`, `getMilliday()`, `getTime()`.

For display (counted from 1, SPEC 3a): `getIsoWeek()` (1-53, the ISO 8601 week), `getIsoWeekday()`
(1 = Monday), `getDayOfWeek()` (a `java.time.DayOfWeek`), `getWeekdayName()` ("Thursday"),
`getQuarterNumber()` and `getWeekOfQuarter()` (`OptionalInt`: 1-4 and 1-13, empty in the leap week).

## Dates in words

| Style | `t.toWords(EmtWords.Style.…)` for 2026@346 |
|---|---|
| `DAY` | `2026 day 346` |
| `QUARTER` (also `toWords()`) | `the 11th Thursday of Q4 2026` |
| `SEASON` | `the 11th Thursday of Fall 2026` |
| `YEAR` | `the 50th Thursday of 2026` |
| `WEEK` | `Thursday of week 50, 2026` |
| `DISPLAY` | `Thursday · week 50 · Q4` |
| `MOON` | `moon 13, day 11, 2026` |

In the leap week the quarter and season styles write `leap Thursday 2026` and the display line
`Thursday · leap week`. `EmtInstant.parseWords(text)` (or `EmtWords.parse`) reads every style except
`DISPLAY` strictly (exact casing and spacing, the right ordinal suffix; "Autumn" as well as "Fall") and
returns 00:00 UTC of that day. English only. Season names follow the northern hemisphere; in contracts
and software use Q1-Q4.

Moons are an optional month-sized label: 13 moons of 28 days, each starting on a Monday
(`getMoon()` 1-13 and `getDayOfMoon()` 1-28, both `OptionalInt`, empty in the leap week). In the leap week
the `MOON` style writes `leap Thursday 2026`, like `QUARTER`.

Recurrences: `EmtCalendar.nthWeekdayOfQuarter(weekYear, quarterNumber, n, DayOfWeek.MONDAY)` gives the
day number of the nth Monday of a quarter (n = 1…13, or -1…-13 from the end; "every third Monday of the
quarter" is days 014, 105, 196 and 287 every year), `EmtCalendar.nthWeekdayOfYear(weekYear, n, weekday)`
the nth weekday of a week-year, and `t.nextQuarterly(3, DayOfWeek.MONDAY)` the start of the next third
Monday of a quarter strictly after `t`.

## Written forms

| Form | Format | Parse |
|---|---|---|
| Stamp `2026@346.53412` | `formatStamp()`, `formatStamp(precision)`, `toString()` | `EmtInstant.parse` |
| Date `2026@346` | `formatDate()` | `EmtInstant.parse` |
| Time alone `534emt`, `534.12emt` | `formatTime(precision)`, `EmtTime.format` | `EmtTime.parse` (also `534 EMT`) |
| Clock face `.534` | `formatClock(precision)` | never parsed |
| Short stamp `@346.534` | `formatShort(precision)` | never parsed |
| Day count `mjd61384.534` | `formatMjd(precision)` | `EmtInstant.parse` (also `MJD 61384.534`) |
| Restricted `2026emt346.534` | `formatRestricted(precision)` | `EmtInstant.parse` |
| URL `2026%40346.534` | `formatUrl(precision)` | `EmtInstant.parseUrl` |
| Duration `0.062d`, `0.625dd`, `6.250cd`, `62.500md`, `62500ud` | `EmtDuration.format(duration, unit, precision)` (`62.5md` needs precision 1) | `EmtDuration.parse` (a `Duration`), `EmtDuration.parseNanos` (`BigInteger`) |
| Duration in words `2 centi`, `2 centidays` | `EmtDuration.formatWords(duration[, style])`, `formatWords(duration, unit, style, precision)` | `EmtDuration.parseWords`, `parseWordsNanos` |

Fractions are **truncated, never rounded**: a stamp names the interval that contains the instant, and
parsing returns the earliest nanosecond inside that interval (the floor of its start if it holds none).
So `parse(s).formatStamp(p)` always gives `s` back, and **14 or more fraction digits carry a nanosecond
exactly**: `EmtInstant.parse(t.formatStamp(14)).equals(t)`. A shorter stamp is a reading, not a lossless
encoding; to persist an instant write 14+ digits (18 at most) or store `toInstant()` / `toUnixNanos()`.
Parse failures throw `java.time.format.DateTimeParseException`.

## Arithmetic

`plusDays`, `plusWeeks`, `plusMillidays`, `plusNanos`, `plus(Duration)`, `minus(Duration)`,
`until(other)` are plain addition on the instant. `plusYears(n)` keeps the day number and clamps a
leap-week day to day 363 in a short year; `plusYears(n, YearOverflow.ERROR)` throws instead.
Durations are `java.time.Duration`. The five units (SPEC 3b) are the constants `EmtDuration.DAY`,
`DECIDAY` (2 h 24 min), `CENTIDAY` (14 min 24 s), `MILLIDAY` (86.4 s) and `MICRODAY` (86.4 ms), also as
nanoseconds in `NS_PER_*` and as `EmtDuration.Unit.DAYS … MICRODAYS` (`d`, `dd`, `cd`, `md`, `ud`);
`EmtDuration.ofDays / ofDecidays / ofCentidays / ofMillidays / ofMicrodays` create them.
`EmtDuration.parse("62.5md")` reads `-?DIGITS[.DIGITS](d|dd|cd|md|ud|µd)` strictly (no spaces, no `+`, no leading
zeros beyond a single `0`, at most 30 integer digits and 18 decimals) and `EmtDuration.parseNanos` returns a `BigInteger` for durations
too long for a `long`. Parsing uses the same rule as for instants, on the magnitude, so `format(parse(s))`
gives `s` back and **14 or more decimals of a day carry a nanosecond duration exactly**.

In words, `formatWords` writes the number exactly as `format` would (truncated, 0 decimals by default)
and the unit name: short style "1 centi", "2 centi" (no plural except "days"), formal style "1 centiday",
"2 centidays"; singular only for exactly 1 or -1. With no unit given it picks the largest unit holding at
least one whole: 30 minutes is "2 centi", 3 hours "1 deci". `parseWords` reads both styles strictly.

`EmtTime.spoken(534)`, `time.toSpoken()` and `instant.toSpoken()` give the spoken English form,
"five thirty-four E M T".

## Adapters

Every conversion goes through the instant. EMT has no time zones: a zone or offset on the way in is
used to find the instant and then dropped; on the way out everything is UTC.

| Type | To EMT | From EMT | Notes |
|---|---|---|---|
| `java.time.Instant` | `EmtInstant.of(instant)` | `toInstant()` | exact, same range |
| `OffsetDateTime` | `EmtInstant.of(odt)` | `toOffsetDateTime()` | result at offset UTC |
| `ZonedDateTime` | `EmtInstant.of(zdt)` | `toZonedDateTime()` | result in zone UTC |
| `LocalDate` | `EmtInstant.ofUtcDay(date)` | `toUtcLocalDate()` | the date is read as a UTC day; gives 00:00 UTC |
| `LocalTime` | `EmtTime.ofUtc(time)` | `EmtTime.toUtcLocalTime()` | UTC time of day |
| any `TemporalAccessor` with an instant | `EmtInstant.from(t)`, `t.query(EmtInstant::from)` | `Instant.from(emt)`, `OffsetDateTime.from(emt)`, `ZonedDateTime.from(emt)`, `DateTimeFormatter.ISO_INSTANT.format(emt)` | `LocalDate`/`LocalDateTime` are refused by `from` (no instant) |
| `java.util.Date` | `EmtInstant.of(date)` | `toDate()` | to `Date` floors to the millisecond |
| `java.sql.Timestamp` | `EmtSql.toEmt(ts)` | `EmtSql.toTimestamp(emt)` | exact (nanoseconds) |
| epoch milliseconds | `EmtInstant.ofEpochMilli(ms)` | `toEpochMilli()` | floors |
| Unix nanoseconds | `EmtInstant.ofUnixNanos(long or BigInteger)` | `toUnixNanos()`, `toUnixNanosExact()` | exact |
| Jackson 2 (`emt-jackson`) | `mapper.registerModule(new EmtModule())` | | JSON strings only; the default writes 18-digit stamps (lossless; 14 digits already are), `new EmtModule(5)` writes shorter readings, `EmtModule.lossless()` writes Unix nanoseconds as a string; reads all of them (Unix-nanosecond strings of at most 26 digits, no leading zeros) |
| Jackson 3 (`emt-jackson3`, Java 17+) | `JsonMapper.builder().addModule(new org.earthmetrictime.jackson3.EmtModule()).build()` | | identical behaviour to the Jackson 2 module |
| Joda-Time (`emt-joda`) | `EmtJoda.toEmt(readableInstant)`, `EmtJoda.ofUtcDay(localDate)` | `EmtJoda.toJodaInstant`, `toDateTime`, `toUtcLocalDate` | Joda is millisecond resolution: to Joda floors |

## A stamp looks like an e-mail address

`2026@346.534` has the shape of `user@host`. Measured in this library's tests:

- **Hibernate Validator's `@Email` (Bean Validation) accepts `2026@346.534`, `2026@046.534` and
  `2026@100.5` as valid e-mail addresses.** Do not rely on `@Email` to keep stamps out of an address
  field, and do not let an "e-mail-looking string" heuristic or a log scrubber treat stamps as addresses.
- Apache Commons Validator's `EmailValidator` and `UrlValidator` reject all three.
- `http://2026@046.534/` parses as user `2026` at host `046.534`. Never put a stamp right after `//`;
  use `formatUrl` in a path or query (`.../t/2026%40346.534`) and `parseUrl` to read it.
- Where `@` is forbidden use `formatRestricted` (`2026emt346.534`) and nothing else.
- Keep machine logs on ISO 8601 UTC (`toInstant().toString()`) and carry the stamp as an extra field.
- In HTML and Markdown, show stamps in code formatting so they are not auto-linked.

## Build and test

```sh
mvn verify                        # JDK 8+ and Maven 3.9; tests read ../../vectors/vectors.json
mvn -Prelease -Dgpg.skip verify   # also sources/javadoc jars; refuses to run below JDK 17
```

## Licence

Licensed under either of the MIT licence ([LICENSE-MIT](LICENSE-MIT)) or the Apache License 2.0
([LICENSE-APACHE](LICENSE-APACHE)), at your option. Both texts are inside every jar, under `META-INF/`.

Source: https://github.com/wrodenbusch/metric-time · Issues: https://github.com/wrodenbusch/metric-time/issues ·
Website: https://earthmetrictime.org

See [STATUS.md](STATUS.md) for exactly what has been run.
