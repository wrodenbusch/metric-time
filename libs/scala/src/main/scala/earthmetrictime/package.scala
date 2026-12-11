/** Earth Metric Time for Scala 3: thin syntax over the Java library `org.earthmetrictime:emt`.
  *
  * {{{
  * import earthmetrictime.*
  *
  * java.time.Instant.now().toEmt.stamp(3)          // "2026@346.534"
  * "2026@346.534".parseEmt                         // Right(2026@346.53400)
  * val Emt(weekYear, day, nsOfDay) = emt"2026@346.534"
  * emt"2026@346".words(EmtWords.Style.DISPLAY)     // "Thursday · week 50 · Q4"
  * }}}
  *
  * The value type is the Java class [[org.earthmetrictime.EmtInstant]]; nothing is re-implemented
  * here. The year number is the ISO 8601 week-numbering year, so the accessor is `weekYear` and
  * there is deliberately no `year`.
  */
package earthmetrictime

import org.earthmetrictime.{EmtCalendar, EmtDuration, EmtInstant, EmtTime, EmtWords, YearOverflow}

import java.time.{DateTimeException, DayOfWeek, Instant, OffsetDateTime, ZonedDateTime}
import java.util.OptionalInt
import scala.concurrent.duration.{FiniteDuration, NANOSECONDS}
import scala.util.control.NonFatal

/** Why a string was not accepted. Parsing is strict: see the specification, section 3. */
final case class EmtParseError(input: String, message: String):
  override def toString: String = s"EmtParseError($message)"

// ---------------------------------------------------------------------------
// conversions from the platform's instant types
// ---------------------------------------------------------------------------

/** A type that denotes an instant and can therefore be read as Earth Metric Time. */
trait ToEmt[-A]:
  def toEmt(a: A): EmtInstant

object ToEmt:
  given ToEmt[Instant] with
    def toEmt(a: Instant): EmtInstant = EmtInstant.of(a)
  given ToEmt[OffsetDateTime] with
    def toEmt(a: OffsetDateTime): EmtInstant = EmtInstant.of(a)
  given ToEmt[ZonedDateTime] with
    def toEmt(a: ZonedDateTime): EmtInstant = EmtInstant.of(a)
  given ToEmt[java.util.Date] with
    def toEmt(a: java.util.Date): EmtInstant = EmtInstant.of(a)

extension [A](a: A)(using conv: ToEmt[A])
  /** The same instant as an [[EmtInstant]]. The conversion goes through the instant, never through calendar fields. */
  def toEmt: EmtInstant = conv.toEmt(a)

  /** `2026@346.53412`; `digits` 0–18, truncated, never rounded. */
  def emtStamp(digits: Int = 5): String = conv.toEmt(a).formatStamp(digits)

  /** `2026@346` */
  def emtDate: String = conv.toEmt(a).formatDate()

  /** `534emt`; `digits` at least 3. */
  def emtTime(digits: Int = 3): String = conv.toEmt(a).formatTime(digits)

// ---------------------------------------------------------------------------
// fields and written forms of an EmtInstant
// ---------------------------------------------------------------------------

extension (e: EmtInstant)
  /** The ISO 8601 week-numbering year. It is NOT the Gregorian year: 1 January 2027 is `2026@368`. */
  def weekYear: Int = e.getWeekYear
  /** Day of the week-year, counted from 0. */
  def day: Int = e.getDay
  def nsOfDay: Long = e.getNsOfDay
  /** 0 = Monday … 6 = Sunday, for arithmetic. For display use `isoWeekday` or `dayOfWeek`. */
  def weekday: Int = e.getWeekday
  /** Week of the week-year, counted from 0, for arithmetic. For display use `isoWeek`. */
  def week: Int = e.getWeek
  /** 0–3; 4 means the leap week, which belongs to no quarter. For display use `quarterNumber`. */
  def quarter: Int = e.getQuarter
  /** ISO 8601 week number, 1–53 (a display label). */
  def isoWeek: Int = e.getIsoWeek
  /** ISO weekday, 1 = Monday … 7 = Sunday. */
  def isoWeekday: Int = e.getIsoWeekday
  def dayOfWeek: DayOfWeek = e.getDayOfWeek
  /** `"Thursday"` */
  def weekdayName: String = e.getWeekdayName
  /** Quarter label 1–4; `None` in the leap week. */
  def quarterNumber: Option[Int] = toOption(e.getQuarterNumber)
  /** Week of the quarter, 1–13; `None` in the leap week. */
  def weekOfQuarter: Option[Int] = toOption(e.getWeekOfQuarter)
  /** Moon 1–13 (the optional four-week division); `None` in the leap week. */
  def moon: Option[Int] = toOption(e.getMoon)
  /** Day of the moon, 1–28; `None` in the leap week. */
  def dayOfMoon: Option[Int] = toOption(e.getDayOfMoon)
  /** This day in words: `"the 11th Thursday of Q4 2026"` by default; see [[org.earthmetrictime.EmtWords.Style]]. */
  def words(style: EmtWords.Style = EmtWords.Style.QUARTER): String = e.toWords(style)
  def leapWeek: Boolean = e.isLeapWeek
  def longYear: Boolean = e.isLongYear
  def mjdDay: Long = e.getMjdDay
  def unixDay: Long = e.getUnixDay
  /** Nanoseconds since 1970-01-01T00:00:00Z. A `BigInt`: it overflows a `Long` outside about 1678–2262. */
  def unixNanos: BigInt = BigInt(e.toUnixNanos)
  /** The time of day alone. */
  def time: EmtTime = e.getTime

  /** `2026@346.53412`; `digits` 0–18. 14 or more digits carry the nanosecond exactly. */
  def stamp(digits: Int = 5): String = e.formatStamp(digits)
  /** `2026@346` */
  def date: String = e.formatDate()
  /** `534emt`, `534.12emt`; `digits` at least 3. */
  def timeAlone(digits: Int = 3): String = e.formatTime(digits)
  /** `mjd61384.53412`, the true Modified Julian Date. */
  def mjd(digits: Int = 5): String = e.formatMjd(digits)
  /** `2026emt346.534`: the only fallback where `@` is not allowed. */
  def restricted(digits: Int = 5): String = e.formatRestricted(digits)
  /** `2026%40346.534`: inside a URL path or query. */
  def url(digits: Int = 5): String = e.formatUrl(digits)
  /** `@346.534`: display only, never stored or parsed. */
  def short(digits: Int = 3): String = e.formatShort(digits)
  /** `.534`: clock faces only. */
  def clock(digits: Int = 3): String = e.formatClock(digits)
  /** `five thirty-four E M T` */
  def spoken: String = e.toSpoken

  /** Plain addition on the instant. */
  def +(d: FiniteDuration): EmtInstant = e.plusNanos(d.toNanos)
  def -(d: FiniteDuration): EmtInstant = e.plusNanos(Math.negateExact(d.toNanos))

  /** `this − other` in nanoseconds, exact at any distance. */
  def nanosSince(other: EmtInstant): BigInt = BigInt(e.toUnixNanos.subtract(other.toUnixNanos))

  /** `this − other` as a `FiniteDuration`, or `None` beyond its range of about ±292 years. */
  def since(other: EmtInstant): Option[FiniteDuration] = EmtDurations.toFinite(e.nanosSince(other))

  /** The same day number `n` week-years on; a leap-week day landing in a short year is a `Left`. */
  def plusYearsStrict(n: Long): Either[DateTimeException, EmtInstant] =
    try Right(e.plusYears(n, YearOverflow.ERROR))
    catch case ex: DateTimeException => Left(ex)

private def toOption(o: OptionalInt): Option[Int] = if o.isPresent then Some(o.getAsInt) else None

extension (t: EmtTime)
  def nsOfDay: Long = t.getNsOfDay
  /** 0–999, truncated. */
  def milliday: Int = t.getMilliday
  /** `534emt`, `534.12emt`; `digits` at least 3. */
  def text(digits: Int = 3): String = t.format(digits)
  def spoken: String = t.toSpoken

given Ordering[EmtInstant] = (a, b) => a.compareTo(b)
given Ordering[EmtTime]    = (a, b) => a.compareTo(b)

// ---------------------------------------------------------------------------
// parsing
// ---------------------------------------------------------------------------

private def attempt[A](input: String)(f: String => A): Either[EmtParseError, A] =
  if input == null then Left(EmtParseError("null", "null is not an Earth Metric Time string"))
  else
    try Right(f(input))
    catch case NonFatal(ex) => Left(EmtParseError(input, Option(ex.getMessage).getOrElse(ex.toString)))

extension (s: String)
  /** Strict parse of a stamp (`2026@346.534`), the restricted form or a day count (`mjd61384.534`). Never throws. */
  def parseEmt: Either[EmtParseError, EmtInstant] = attempt(s)(EmtInstant.parse(_))
  def parseEmtOption: Option[EmtInstant] = s.parseEmt.toOption
  /** As `parseEmt`, throwing `java.time.format.DateTimeParseException` instead. */
  def parseEmtOrThrow: EmtInstant = EmtInstant.parse(s)
  /** As `parseEmt`, also accepting the `%40` spelling used inside URLs. */
  def parseEmtUrl: Either[EmtParseError, EmtInstant] = attempt(s)(EmtInstant.parseUrl(_))
  /** `534emt`, `534.12emt`, `534 EMT`: a time of day alone. */
  def parseEmtTime: Either[EmtParseError, EmtTime] = attempt(s)(EmtTime.parse(_))
  /** Strict reading of a date in words (`"the 11th Thursday of Q4 2026"`, `"2026 day 346"`, …): the start of that day. */
  def parseEmtWords: Either[EmtParseError, EmtInstant] = attempt(s)(EmtInstant.parseWords(_))
  /** `0.0625d`, `62.5md`, `10ud`, `-1.5d` as signed nanoseconds (a `BigInt`; at most 30 integer digits). */
  def parseEmtDuration: Either[EmtParseError, BigInt] = attempt(s)(x => BigInt(EmtDuration.parseNanos(x)))
  /** `"2 centi"`, `"1 deciday"`, `"0.5 days"` as signed nanoseconds; strict (SPEC 3b). */
  def parseEmtDurationWords: Either[EmtParseError, BigInt] =
    attempt(s)(x => BigInt(EmtDuration.parseWordsNanos(x)))

extension (sc: StringContext)
  /** `emt"2026@346.534"`: a stamp literal, checked when it is evaluated (it throws on an invalid stamp). */
  def emt(args: Any*): EmtInstant = EmtInstant.parse(sc.s(args*))

/** Construction and pattern matching.
  * {{{
  * instant match
  *   case Emt(weekYear, day, nsOfDay) => ...
  * }}}
  */
object Emt:
  def apply(weekYear: Int, day: Int, nsOfDay: Long = 0L): EmtInstant = EmtInstant.of(weekYear, day, nsOfDay)
  def now(): EmtInstant = EmtInstant.now()
  def ofUnixNanos(nanos: BigInt): EmtInstant = EmtInstant.ofUnixNanos(nanos.bigInteger)
  def unapply(e: EmtInstant): Some[(Int, Int, Long)] = Some((e.getWeekYear, e.getDay, e.getNsOfDay))

  /** Day number of the `n`th `weekday` of a quarter (1–4); `n` = 1…13, or −1…−13 from the end. */
  def nthWeekdayOfQuarter(weekYear: Int, quarterNumber: Int, n: Int, weekday: DayOfWeek): Int =
    EmtCalendar.nthWeekdayOfQuarter(weekYear.toLong, quarterNumber, n, weekday)
  /** Day number of the `n`th `weekday` of a week-year; `n` is the ISO week, or negative from the end. */
  def nthWeekdayOfYear(weekYear: Int, n: Int, weekday: DayOfWeek): Int =
    EmtCalendar.nthWeekdayOfYear(weekYear.toLong, n, weekday)

/** Pattern matching on dates in words: `case EmtWordsDate(instant) => ...` matches exactly what `parseEmtWords` accepts. */
object EmtWordsDate:
  def unapply(s: String): Option[EmtInstant] = s.parseEmtWords.toOption

/** Pattern matching on text: `case EmtStamp(instant) => ...` matches exactly the strings `parseEmt` accepts. */
object EmtStamp:
  def unapply(s: String): Option[EmtInstant] = s.parseEmtOption

// ---------------------------------------------------------------------------
// durations
// ---------------------------------------------------------------------------

/** Bridges between EMT durations and `scala.concurrent.duration.FiniteDuration`.
  *
  * A `FiniteDuration` is a count of nanoseconds in a `Long` (about ±292 years), so every conversion
  * here is exact or absent: nothing is rounded and nothing saturates.
  */
object EmtDurations:
  private val Max = BigInt(Long.MaxValue)

  /** The five units of SPEC 3b, exactly. */
  val Day: FiniteDuration      = FiniteDuration(EmtCalendar.NS_PER_DAY, NANOSECONDS)
  val Deciday: FiniteDuration  = FiniteDuration(EmtDuration.NS_PER_DECIDAY, NANOSECONDS)
  val Centiday: FiniteDuration = FiniteDuration(EmtDuration.NS_PER_CENTIDAY, NANOSECONDS)
  val Milliday: FiniteDuration = FiniteDuration(EmtDuration.NS_PER_MILLIDAY, NANOSECONDS)
  val Microday: FiniteDuration = FiniteDuration(EmtDuration.NS_PER_MICRODAY, NANOSECONDS)

  /** A duration in words: `"2 centi"` (short, the default) or `"2 centidays"` (formal). `unit = None`
    * picks the largest unit holding at least one whole; the number is truncated toward zero.
    */
  def words(nanos: BigInt, unit: Option[EmtDuration.Unit] = None,
            style: EmtDuration.WordStyle = EmtDuration.WordStyle.SHORT, digits: Int = 0): String =
    EmtDuration.formatWordsNanos(nanos.bigInteger, unit.orNull, style, digits)

  /** Parses a duration in words; a `Left` if malformed or beyond the range of `FiniteDuration`. */
  def parseWordsFinite(s: String): Either[EmtParseError, FiniteDuration] =
    s.parseEmtDurationWords.flatMap(n =>
      toFinite(n).toRight(EmtParseError(s, "duration beyond the range of FiniteDuration (about 292 years)")))

  /** `None` when the nanoseconds do not fit a `FiniteDuration` (magnitude above 2^63 − 1 ns). */
  def toFinite(nanos: BigInt): Option[FiniteDuration] =
    if nanos.abs <= Max then Some(FiniteDuration(nanos.toLong, NANOSECONDS)) else None

  /** Parses a written duration; a `Left` if it is malformed or beyond the range of `FiniteDuration`. */
  def parseFinite(s: String): Either[EmtParseError, FiniteDuration] =
    s.parseEmtDuration.flatMap(n =>
      toFinite(n).toRight(EmtParseError(s, "duration beyond the range of FiniteDuration (about 292 years)")))

  extension (d: FiniteDuration)
    /** `0.062d`, `62.5md`, `62500ud`; truncated toward zero. 14 digits of a day are exact. */
    def emtFormat(unit: EmtDuration.Unit = EmtDuration.Unit.DAYS, digits: Int = 3): String =
      EmtDuration.formatNanos(d.toNanos, unit, digits)
    /** `"2 centi"`, or `"2 centidays"` with `style = FORMAL`; see [[EmtDurations.words]]. */
    def emtWords(unit: Option[EmtDuration.Unit] = None,
                 style: EmtDuration.WordStyle = EmtDuration.WordStyle.SHORT, digits: Int = 0): String =
      words(BigInt(d.toNanos), unit, style, digits)

  extension (n: Long)
    /** `n` millidays (86.4 s each) exactly; throws `ArithmeticException` beyond the range of `FiniteDuration`. */
    def millidays: FiniteDuration = FiniteDuration(Math.multiplyExact(n, 86_400_000_000L), NANOSECONDS)
    /** `n` decidays (2 h 24 min each) exactly. */
    def decidays: FiniteDuration = FiniteDuration(Math.multiplyExact(n, EmtDuration.NS_PER_DECIDAY), NANOSECONDS)
    /** `n` centidays (14 min 24 s each) exactly. */
    def centidays: FiniteDuration = FiniteDuration(Math.multiplyExact(n, EmtDuration.NS_PER_CENTIDAY), NANOSECONDS)
    /** `n` microdays (86.4 ms each) exactly. */
    def microdays: FiniteDuration = FiniteDuration(Math.multiplyExact(n, 86_400_000L), NANOSECONDS)
    /** `n` days of exactly 86 400 s. */
    def emtDays: FiniteDuration = FiniteDuration(Math.multiplyExact(n, 86_400_000_000_000L), NANOSECONDS)
