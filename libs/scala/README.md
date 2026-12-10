# Earth Metric Time for Scala

Earth Metric Time (EMT) writes any instant as a week-year, a day number and the decimal fraction of the
UTC day elapsed, as in `2026@346.534`. This is a thin layer of Scala 3 syntax — extension methods, an
`Ordering`, a string interpolator and extractors — over the Java library `com.earthmetrictime:emt`;
the calendar arithmetic itself is not re-implemented here.

## Install

Not published yet. Build the Java library and this one into your local Maven repository:

    (cd libs/java  && mvn -DskipTests -pl emt -am install)
    (cd libs/scala && mvn install)

then depend on `com.earthmetrictime:emt-scala_3:0.1.0-SNAPSHOT`
(sbt: `"com.earthmetrictime" % "emt-scala_3" % "0.1.0-SNAPSHOT"`, with `resolvers += Resolver.mavenLocal`).
Scala 3.3 LTS or later, Java 11 or later. Scala 2.13 is not supported.

## Example

```scala
import earthmetrictime.*

java.time.Instant.now().toEmt.stamp(3)            // "2026@346.534"
"2026@346.534".parseEmt                           // Right(2026@346.53400); never throws
val Emt(weekYear, day, nsOfDay) = emt"2026@346.534": @unchecked
List(emt"2027@000", emt"2026@346").sorted         // Ordering[EmtInstant] is given
```

## `weekYear`, never `year`

The year number is the ISO 8601 week-numbering year. It differs from the Gregorian year on a few days
around most New Years: `Instant.parse("2027-01-01T00:00:00Z").emtDate` is `"2026@368"`. There is
deliberately no `year` accessor; convert to other calendars through the instant (`toInstant`), never by
copying the year number. Days, weeks, weekdays and quarters count from 0; weekday 0 is Monday.

## What is in it

| You have | You write | You get |
|---|---|---|
| `Instant`, `OffsetDateTime`, `ZonedDateTime`, `java.util.Date` (anything with a `ToEmt` given) | `.toEmt`, `.emtStamp(digits = 5)`, `.emtDate`, `.emtTime(digits = 3)` | `EmtInstant` / `String` |
| `EmtInstant` | `.weekYear .day .nsOfDay .weekday .week .quarter .leapWeek .longYear .mjdDay .unixDay .unixNanos .time` | fields (`unixNanos` is a `BigInt`) |
| `EmtInstant` | `.stamp(d) .date .timeAlone(d) .mjd(d) .restricted(d) .url(d) .short(d) .clock(d) .spoken` | every written form |
| `EmtInstant` | `+ FiniteDuration`, `- FiniteDuration`, `.since(other)`, `.nanosSince(other)`, `.plusYearsStrict(n)` | arithmetic; `since` is `None` beyond ±292 years |
| `String` | `.parseEmt`, `.parseEmtUrl`, `.parseEmtTime`, `.parseEmtDuration` | `Either[EmtParseError, …]` |
| `String` | `.parseEmtOption`, `.parseEmtOrThrow`, `emt"…"` | `Option`, or throwing |
| pattern | `case Emt(weekYear, day, nsOfDay)`, `case EmtStamp(instant)` (on a `String`) | extractors |
| `FiniteDuration` | `import EmtDurations.*`: `.emtFormat(unit, digits)`, `500L.millidays`, `10L.microdays`, `7L.emtDays`, `parseFinite(s)`, `toFinite(nanos)` | durations |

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

See `STATUS.md` for what has been tested.
