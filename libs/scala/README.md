# Earth Metric Time for Scala

Earth Metric Time (EMT) writes any instant as a week-year, a day number and the decimal fraction of the
UTC day elapsed, as in `2026@346.534`. This is a thin layer of Scala 3 syntax — extension methods, an
`Ordering`, a string interpolator and extractors — over the Java library `org.earthmetrictime:emt`;
the calendar arithmetic itself is not re-implemented here.

## Install

**Not yet published.** Once version 0.1.0 is on Maven Central, this will work:

```scala
// sbt
libraryDependencies += "org.earthmetrictime" % "emt-scala_3" % "0.1.0"
```

(Maven: `org.earthmetrictime:emt-scala_3:0.1.0`.) Until then, install both libraries into your local
Maven repository and add `resolvers += Resolver.mavenLocal`:

    (cd libs/java  && mvn -DskipTests -pl emt -am install)
    (cd libs/scala && mvn install)

Scala 3.3 LTS or later. Compiled for Java 11; tested on JDK 17 and 21 only. Scala 2.13 is not supported.

## Example

```scala
import earthmetrictime.*

java.time.Instant.now().toEmt.stamp(3)            // "2026@346.534"
"2026@346.534".parseEmt                           // Right(2026@346.53400); never throws
val Emt(weekYear, day, nsOfDay) = emt"2026@346.534": @unchecked
List(emt"2027@000", emt"2026@346").sorted         // Ordering[EmtInstant] is given
emt"2026@346".words(EmtWords.Style.DISPLAY)        // "Thursday · week 50 · Q4"
emt"2026@346".words(EmtWords.Style.MOON)           // "moon 13, day 11, 2026"
"2cd".parseEmtDuration                            // Right(1728000000000): 2 centidays, in ns
EmtDurations.words(BigInt(EmtDurations.Centiday.toNanos) * 2)   // "2 centi"
```

## `weekYear`, never `year`

The year number is the ISO 8601 week-numbering year. It differs from the Gregorian year on a few days
around most New Years: `Instant.parse("2027-01-01T00:00:00Z").emtDate` is `"2026@368"`. There is
deliberately no `year` accessor; convert to other calendars through the instant (`toInstant`), never by
copying the year number.

The day number counts from 0 (it measures days elapsed), and so do the arithmetic fields `week`,
`weekday` (0 = Monday) and `quarter`. For display, weeks, weekdays and quarters are labels counted from 1:
`isoWeek`, `isoWeekday`, `quarterNumber`, `weekOfQuarter`, so 2026@346 is "Thursday · week 50 · Q4".

## What is in it

| You have | You write | You get |
|---|---|---|
| `Instant`, `OffsetDateTime`, `ZonedDateTime`, `java.util.Date` (anything with a `ToEmt` given) | `.toEmt`, `.emtStamp(digits = 5)`, `.emtDate`, `.emtTime(digits = 3)` | `EmtInstant` / `String` |
| `EmtInstant` | `.weekYear .day .nsOfDay .weekday .week .quarter .leapWeek .longYear .mjdDay .unixDay .unixNanos .time` | fields (`unixNanos` is a `BigInt`) |
| `EmtInstant` | `.isoWeek .isoWeekday .dayOfWeek .weekdayName .quarterNumber .weekOfQuarter .moon .dayOfMoon` | 1-based display labels (`quarterNumber`, `weekOfQuarter`, `moon` 1–13 and `dayOfMoon` 1–28 are `Option[Int]`, `None` in the leap week) |
| `EmtInstant` | `.words(style = QUARTER)` with `EmtWords.Style.DAY / QUARTER / SEASON / YEAR / WEEK / DISPLAY / MOON` | `"2026 day 346"`, `"the 11th Thursday of Q4 2026"`, `"the 11th Thursday of Fall 2026"`, `"the 50th Thursday of 2026"`, `"Thursday of week 50, 2026"`, `"Thursday · week 50 · Q4"`, `"moon 13, day 11, 2026"` |
| `String` | `.parseEmtWords`, `case EmtWordsDate(instant)` | strict reading of those forms (not `DISPLAY`) → 00:00 UTC of the day |
| `Emt` | `Emt.nthWeekdayOfQuarter(weekYear, q, n, DayOfWeek.MONDAY)`, `Emt.nthWeekdayOfYear(weekYear, n, weekday)`; on an instant, the Java `.nextQuarterly(n, weekday)` | recurrences (n = 1…13 or −1…−13 per quarter) |
| `EmtInstant` | `.stamp(d) .date .timeAlone(d) .mjd(d) .restricted(d) .url(d) .short(d) .clock(d) .spoken` | every written form |
| `EmtInstant` | `+ FiniteDuration`, `- FiniteDuration`, `.since(other)`, `.nanosSince(other)`, `.plusYearsStrict(n)` | arithmetic; `since` is `None` beyond ±292 years |
| `String` | `.parseEmt`, `.parseEmtUrl`, `.parseEmtTime`, `.parseEmtDuration` | `Either[EmtParseError, …]` |
| `String` | `.parseEmtOption`, `.parseEmtOrThrow`, `emt"…"` | `Option`, or throwing |
| pattern | `case Emt(weekYear, day, nsOfDay)`, `case EmtStamp(instant)` (on a `String`) | extractors |
| `FiniteDuration` | `import EmtDurations.*`: `.emtFormat(unit, digits)` (units `DAYS DECIDAYS CENTIDAYS MILLIDAYS MICRODAYS`: `d dd cd md ud`), `2L.decidays`, `2L.centidays`, `500L.millidays`, `10L.microdays`, `7L.emtDays`, `parseFinite(s)`, `toFinite(nanos)` | durations |
| constants | `EmtDurations.Day`, `Deciday` (2 h 24 min), `Centiday` (14 min 24 s), `Milliday` (86.4 s), `Microday` (86.4 ms) | `FiniteDuration`, exact |
| durations in words | `EmtDurations.words(nanos, unit = None, style = SHORT, digits = 0)`, `d.emtWords(...)`; `"…".parseEmtDurationWords`, `parseWordsFinite(s)` | `"2 centi"` (short: no plural except days) or `"2 centidays"` (`EmtDuration.WordStyle.FORMAL`); `None` = the largest unit holding one whole |

Everything else (`plusDays`, `plusYears`, `toInstant`, `toOffsetDateTime`, …) is the Java API, used directly.

`FiniteDuration` is a `Long` of nanoseconds, about ±292 years. Conversions here are exact or absent:
`toFinite` returns `None`, `parseFinite` a `Left`, and `n.millidays` throws `ArithmeticException` when the
value does not fit — nothing is rounded or saturated. `parseEmtDuration` returns a `BigInt` and always fits.

The `emt"…"` interpolator is checked when it runs, not at compile time: an invalid stamp throws
`DateTimeParseException` at that point.

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host`. Do not pass stamps to e-mail validators or linkifiers (Hibernate
Validator's `@Email` accepts them — see `libs/java/STATUS.md`), never put one directly after `//` in a URL
(use `.url(digits)`, which writes `%40`), and where `@` is forbidden use `.restricted(digits)` and nothing else.

## Licence

Licensed under either of the MIT licence (`LICENSE-MIT`) or the Apache License 2.0 (`LICENSE-APACHE`), at
your option. Both texts are inside the jar, under `META-INF/`.

Source: https://github.com/wrodenbusch/metric-time · Website: https://earthmetrictime.org

See `STATUS.md` for what has been tested.
