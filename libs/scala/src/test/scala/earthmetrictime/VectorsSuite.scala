package earthmetrictime

import org.earthmetrictime.{EmtDuration, EmtInstant, EmtTime, EmtWords}
import com.fasterxml.jackson.databind.{JsonNode, ObjectMapper}
import earthmetrictime.EmtDurations.*

import java.io.File
import java.math.BigInteger
import java.time.{DayOfWeek, Instant, OffsetDateTime, ZoneId, ZoneOffset, ZonedDateTime}
import scala.concurrent.duration.*
import scala.jdk.CollectionConverters.*

/** Runs the whole of vectors/vectors.json through the Scala surface. */
class VectorsSuite extends munit.FunSuite:

  private lazy val doc: JsonNode =
    val path = sys.env.getOrElse("EMT_VECTORS", "../../vectors/vectors.json")
    ObjectMapper().readTree(File(path))

  private def section(name: String, expected: Int): Seq[JsonNode] =
    val rows = doc.get(name).elements().asScala.toSeq
    assertEquals(rows.size, expected, s"size of section $name")
    rows

  private def big(n: JsonNode, field: String): BigInt = BigInt(n.get(field).asText)

  test("the vectors are specification 1.0 draft 7"):
    assertEquals(doc.get("spec_version").asText, "1.0-draft7")

  test("instants: all 6576 rows, fields, forms, conversions, extractor"):
    val rows = section("instants", 6576)
    var visited = 0
    for r <- rows do
      val ns = big(r, "unix_ns")
      val e  = Emt.ofUnixNanos(ns)
      val clue = s"unix_ns $ns"
      assertEquals(e.unixNanos, ns, clue)
      assertEquals(e.weekYear, r.get("week_year").asInt, clue)
      assertEquals(e.day, r.get("day").asInt, clue)
      assertEquals(BigInt(e.nsOfDay), big(r, "ns_of_day"), clue)
      assertEquals(e.weekday, r.get("weekday").asInt, clue)
      assertEquals(e.week, r.get("week").asInt, clue)
      assertEquals(e.quarter, r.get("quarter").asInt, clue)
      assertEquals(e.leapWeek, r.get("leap_week").asBoolean, clue)
      assertEquals(e.longYear, r.get("long_year").asBoolean, clue)
      assertEquals(e.mjdDay, r.get("mjd_day").asLong, clue)
      assertEquals(e.date, r.get("date").asText, clue)
      assertEquals(e.stamp(3), r.get("stamp3").asText, clue)
      assertEquals(e.stamp(), r.get("stamp5").asText, clue)
      assertEquals(e.stamp(9), r.get("stamp9").asText, clue)
      assertEquals(e.restricted(3), r.get("restricted3").asText, clue)
      assertEquals(e.url(3), r.get("url3").asText, clue)
      assertEquals(e.short(), r.get("short3").asText, clue)
      assertEquals(e.timeAlone(), r.get("time3").asText, clue)
      assertEquals(e.timeAlone(5), r.get("time5").asText, clue)
      assertEquals(e.time.text(5), r.get("time5").asText, clue)
      assertEquals(e.clock(), r.get("clock3").asText, clue)
      assertEquals(e.clock(5), r.get("clock5").asText, clue)
      assertEquals(e.mjd(0), r.get("mjd0").asText, clue)
      assertEquals(e.mjd(3), r.get("mjd3").asText, clue)
      assertEquals(e.mjd(), r.get("mjd5").asText, clue)

      // the platform types, through the ToEmt syntax
      val instant: Instant = e.toInstant
      assertEquals(instant.toEmt, e, clue)
      assertEquals(instant.emtStamp(), r.get("stamp5").asText, clue)
      assertEquals(instant.emtStamp(9), r.get("stamp9").asText, clue)
      assertEquals(instant.emtDate, r.get("date").asText, clue)
      assertEquals(instant.emtTime(5), r.get("time5").asText, clue)
      val odt: OffsetDateTime = instant.atOffset(ZoneOffset.ofHoursMinutes(5, 45))
      assertEquals(odt.toEmt, e, clue)
      assertEquals(odt.emtStamp(3), r.get("stamp3").asText, clue)
      val zdt: ZonedDateTime = instant.atZone(ZoneId.of("Pacific/Kiritimati"))
      assertEquals(zdt.toEmt, e, clue)
      assertEquals(zdt.emtStamp(3), r.get("stamp3").asText, clue)

      // extractor, constructor, interpolator, string syntax
      e match
        case Emt(wy, d, nsod) =>
          assertEquals((wy, d, BigInt(nsod)), (r.get("week_year").asInt, r.get("day").asInt, big(r, "ns_of_day")), clue)
          assertEquals(Emt(wy, d, nsod), e, clue)
      val s18 = e.stamp(18)
      assertEquals(emt"$s18", e, clue)
      assertEquals(s18.parseEmt, Right(e), clue)
      assertEquals(e.mjd(14).parseEmtOption, Some(e), clue)
      assertEquals(e.url(18).parseEmtUrl, Right(e), clue)
      s18 match
        case EmtStamp(back) => assertEquals(back, e, clue)
        case _              => fail(s"EmtStamp did not match $s18")
      assertEquals(e.nanosSince(Emt.ofUnixNanos(0)), ns, clue)
      visited += 1
    assertEquals(visited, 6576)

  test("instants: Ordering sorts by instant"):
    val rows = section("instants", 6576)
    val es   = rows.map(r => Emt.ofUnixNanos(big(r, "unix_ns")))
    val sorted = scala.util.Random(1).shuffle(es).sorted
    assertEquals(sorted.map(_.unixNanos), es.map(_.unixNanos).sorted)
    assertEquals(es.max.unixNanos, es.map(_.unixNanos).max)

  test("parse_ok: 29"):
    for c <- section("parse_ok", 29) do
      val in = c.get("input").asText
      assertEquals(in.parseEmt.map(_.unixNanos), Right(big(c, "unix_ns")), in)
      assertEquals(in.parseEmtOrThrow.unixNanos, big(c, "unix_ns"), in)
      assert(EmtStamp.unapply(in).isDefined, in)

  test("parse_bad: 41 rejected without throwing"):
    for c <- section("parse_bad", 41) do
      val in = c.asText
      assert(in.parseEmt.isLeft, s"accepted: $in")
      assertEquals(in.parseEmtOption, None, in)
      assert(EmtStamp.unapply(in).isEmpty, in)
      intercept[java.time.DateTimeException](in.parseEmtOrThrow)
      intercept[java.time.DateTimeException](emt"$in")
    assert((null: String).parseEmt.isLeft)

  test("parse_url_ok: 3"):
    for c <- section("parse_url_ok", 3) do
      assertEquals(c.get("input").asText.parseEmtUrl.map(_.unixNanos), Right(big(c, "unix_ns")))

  test("time_ok: 9 and time_bad: 17"):
    for c <- section("time_ok", 9) do
      assertEquals(c.get("input").asText.parseEmtTime.map(t => BigInt(t.nsOfDay)), Right(big(c, "ns_of_day")))
    for c <- section("time_bad", 17) do
      assert(c.asText.parseEmtTime.isLeft, s"accepted: ${c.asText}")

  test("years: 863"):
    for y <- section("years", 863) do
      val first = Emt(y.get("week_year").asInt, 0)
      assertEquals(first.unixDay, y.get("start_unix_day").asLong)
      assertEquals(first.longYear, y.get("length").asInt == 371)
      assertEquals(first.getYearLength, y.get("length").asInt)

  test("plus_years: 9, clamp and strict"):
    for c <- section("plus_years", 9) do
      val start = Emt(c.get("week_year").asInt, c.get("day").asInt, 12345L)
      val want  = Emt(c.get("result_week_year").asInt, c.get("result_day").asInt, 12345L)
      assertEquals(start.plusYears(c.get("years").asLong), want)
      assertEquals(start.plusYearsStrict(c.get("years").asLong).isLeft, c.get("clamped").asBoolean)
      if !c.get("clamped").asBoolean then assertEquals(start.plusYearsStrict(c.get("years").asLong), Right(want))

  test("durations: 9, formatted from FiniteDuration"):
    for c <- section("durations", 9) do
      val d = toFinite(big(c, "ns")).get
      assertEquals(d.emtFormat(), c.get("d3").asText)
      assertEquals(d.emtFormat(digits = 6), c.get("d6").asText)
      assertEquals(d.emtFormat(EmtDuration.Unit.MILLIDAYS, 1), c.get("md1").asText)
      assertEquals(d.emtFormat(EmtDuration.Unit.MILLIDAYS, 0), c.get("md0").asText)
      assertEquals(d.emtFormat(EmtDuration.Unit.MICRODAYS, 0), c.get("ud0").asText)

  test("duration_ok: 27 and duration_bad: 26"):
    var beyondFinite = 0
    for c <- section("duration_ok", 27) do
      val in = c.get("input").asText
      val ns = big(c, "ns")
      assertEquals(in.parseEmtDuration, Right(ns), in)
      if ns.abs <= BigInt(Long.MaxValue) then assertEquals(parseFinite(in).map(_.toNanos), Right(ns.toLong), in)
      else
        beyondFinite += 1
        assert(parseFinite(in).isLeft, in)
        assertEquals(toFinite(ns), None)
    assertEquals(beyondFinite, 1, "exactly one row is beyond FiniteDuration")
    for c <- section("duration_bad", 26) do
      assert(c.asText.parseEmtDuration.isLeft, s"accepted: ${c.asText}")
      assert(parseFinite(c.asText).isLeft, s"accepted: ${c.asText}")

  test("duration_roundtrip: 200 rows x 5 forms"):
    val forms = Seq(("d18", EmtDuration.Unit.DAYS, 18), ("d14", EmtDuration.Unit.DAYS, 14),
      ("md15", EmtDuration.Unit.MILLIDAYS, 15), ("ud12", EmtDuration.Unit.MICRODAYS, 12), ("d6", EmtDuration.Unit.DAYS, 6))
    for r <- section("duration_roundtrip", 200); (key, unit, digits) <- forms do
      val d = toFinite(big(r, "ns")).get
      val s = r.get(key).asText
      assertEquals(d.emtFormat(unit, digits), s)
      assertEquals(s.parseEmtDuration, Right(big(r, s"parsed_$key")), s)
      assertEquals(parseFinite(s).map(_.emtFormat(unit, digits)), Right(s))
      if key != "d6" then assertEquals(parseFinite(s), Right(d), s)

  test("roundtrip: 407 rows at 12, 14 and 18 digits"):
    for r <- section("roundtrip", 407) do
      val e = Emt.ofUnixNanos(big(r, "unix_ns"))
      for p <- Seq(12, 14, 18) do
        val stamp = r.get(s"stamp$p").asText
        val mjd   = r.get(s"mjd$p").asText
        assertEquals(e.stamp(p), stamp)
        assertEquals(e.mjd(p), mjd)
        assertEquals(stamp.parseEmt.map(_.unixNanos), Right(big(r, s"parsed$p")), stamp)
        assertEquals(mjd.parseEmt.map(_.unixNanos), Right(big(r, s"parsed$p")), mjd)
        assertEquals(stamp.parseEmt.map(_.stamp(p)), Right(stamp))
        assertEquals(emt"$stamp".mjd(p), mjd)
      assertEquals(e.timeAlone(18), r.get("time18").asText)
      assertEquals(r.get("time18").asText.parseEmtTime.map(_.nsOfDay), Right(e.nsOfDay))

  test("spoken: 1000"):
    for r <- section("spoken", 1000) do
      val m = r.get("millidays").asInt
      val t = EmtTime.ofNsOfDay(m * 86_400_000_000L)
      assertEquals(t.milliday, m)
      assertEquals(t.spoken, r.get("text").asText)
      assertEquals(Emt(2026, 346, t.nsOfDay).spoken, r.get("text").asText)

  private def optInt(n: JsonNode): Option[Int] = if n.isNull then None else Some(n.asInt)

  test("words: 377 rows, labels, every style, strict reading"):
    val styles = Seq("day" -> EmtWords.Style.DAY, "quarter" -> EmtWords.Style.QUARTER,
      "season" -> EmtWords.Style.SEASON, "year" -> EmtWords.Style.YEAR, "week" -> EmtWords.Style.WEEK,
      "display" -> EmtWords.Style.DISPLAY)
    for r <- section("words", 377) do
      val y = r.get("week_year").asInt
      val d = (r.get("iso_week").asInt - 1) * 7 + r.get("iso_weekday").asInt - 1
      val e = Emt(y, d)
      val clue = s"$y day $d"
      assertEquals(e.isoWeek, r.get("iso_week").asInt, clue)
      assertEquals(e.isoWeekday, r.get("iso_weekday").asInt, clue)
      assertEquals(e.dayOfWeek, DayOfWeek.of(r.get("iso_weekday").asInt), clue)
      assertEquals(e.quarterNumber, optInt(r.get("quarter_number")), clue)
      assertEquals(e.weekOfQuarter, optInt(r.get("week_of_quarter")), clue)
      assertEquals(e.weekdayName, r.get("weekday_name").asText, clue)
      assertEquals(e.leapWeek, r.get("leap_week").asBoolean, clue)
      assertEquals(e.words(), r.get("quarter").asText, clue)
      for (key, style) <- styles do
        val want = r.get(key).asText
        assertEquals(e.words(style), want, s"$clue $key")
        if style != EmtWords.Style.DISPLAY then
          assertEquals(want.parseEmtWords, Right(e), want)
          want match
            case EmtWordsDate(back) => assertEquals(back, e)
            case _                  => fail(s"EmtWordsDate did not match $want")
      val season = r.get("season").asText
      if season.contains(" Fall ") then assertEquals(season.replace(" Fall ", " Autumn ").parseEmtWords, Right(e))

  test("words_bad: 17 rejected without throwing"):
    for r <- section("words_bad", 17) do
      val s = r.asText
      assert(s.parseEmtWords.isLeft, s)
      assert(EmtWordsDate.unapply(s).isEmpty, s)

  test("recur_quarter: 60, recur_year: 25"):
    for r <- section("recur_quarter", 60) do
      assertEquals(Emt.nthWeekdayOfQuarter(r.get("week_year").asInt, r.get("quarter_number").asInt, r.get("n").asInt,
        DayOfWeek.of(r.get("iso_weekday").asInt)), r.get("day").asInt, r.toString)
    for r <- section("recur_year", 25) do
      assertEquals(Emt.nthWeekdayOfYear(r.get("week_year").asInt, r.get("n").asInt,
        DayOfWeek.of(r.get("iso_weekday").asInt)), r.get("day").asInt, r.toString)

  test("next_quarterly: 60"):
    for r <- section("next_quarterly", 60) do
      val after = Emt.ofUnixNanos(big(r, "after_unix_ns"))
      assertEquals(after.nextQuarterly(r.get("n").asInt, DayOfWeek.of(r.get("iso_weekday").asInt)).unixNanos,
        big(r, "next_unix_ns"), r.toString)

  test("units: 5 constants"):
    val consts = Seq(Day, Deciday, Centiday, Milliday, Microday)
    for (r, i) <- section("units", 5).zipWithIndex do
      assertEquals(BigInt(consts(i).toNanos), big(r, "ns"), r.toString)
      assertEquals(EmtDuration.Unit.values()(i).suffix, r.get("symbol").asText)
    assertEquals(2L.centidays, Centiday * 2)
    assertEquals(1L.decidays, Deciday)

  test("duration_units: 52 rows in dd and cd"):
    val forms = Seq(("dd0", EmtDuration.Unit.DECIDAYS, 0), ("dd3", EmtDuration.Unit.DECIDAYS, 3),
      ("dd13", EmtDuration.Unit.DECIDAYS, 13), ("cd0", EmtDuration.Unit.CENTIDAYS, 0),
      ("cd2", EmtDuration.Unit.CENTIDAYS, 2), ("cd12", EmtDuration.Unit.CENTIDAYS, 12))
    for r <- section("duration_units", 52) do
      val ns = big(r, "ns")
      for (key, unit, digits) <- forms do
        val want = r.get(key).asText
        toFinite(ns).foreach(d => assertEquals(d.emtFormat(unit, digits), want, s"$ns $key"))
        assertEquals(want.parseEmtDuration, Right(big(r, s"parsed_$key")), want)

  test("duration_words: 50 rows, both styles, auto and fixed units"):
    val forms = Seq(("cd0", EmtDuration.Unit.CENTIDAYS, 0), ("cd2", EmtDuration.Unit.CENTIDAYS, 2),
      ("dd1", EmtDuration.Unit.DECIDAYS, 1), ("d3", EmtDuration.Unit.DAYS, 3),
      ("md0", EmtDuration.Unit.MILLIDAYS, 0), ("ud0", EmtDuration.Unit.MICRODAYS, 0))
    for r <- section("duration_words", 50) do
      val ns = big(r, "ns")
      assertEquals(words(ns), r.get("auto_short").asText)
      assertEquals(words(ns, style = EmtDuration.WordStyle.FORMAL), r.get("auto_formal").asText)
      toFinite(ns).foreach(d => assertEquals(d.emtWords(), r.get("auto_short").asText))
      for (key, unit, digits) <- forms; (prefix, style) <- Seq("short" -> EmtDuration.WordStyle.SHORT,
          "formal" -> EmtDuration.WordStyle.FORMAL) do
        assertEquals(words(ns, Some(unit), style, digits), r.get(s"${prefix}_$key").asText, s"$ns ${prefix}_$key")

  test("duration_words_ok: 19 and duration_words_bad: 24"):
    for r <- section("duration_words_ok", 19) do
      val in = r.get("input").asText
      assertEquals(in.parseEmtDurationWords, Right(big(r, "ns")), in)
      assertEquals(parseWordsFinite(in).map(d => BigInt(d.toNanos)), Right(big(r, "ns")), in)
    for r <- section("duration_words_bad", 24) do
      assert(r.asText.parseEmtDurationWords.isLeft, s"accepted: ${r.asText}")

  test("moons: 377 rows, moons_bad: 14"):
    for r <- section("moons", 377) do
      val e = Emt(r.get("week_year").asInt, r.get("day").asInt)
      assertEquals(e.moon, optInt(r.get("moon")), e.date)
      assertEquals(e.dayOfMoon, optInt(r.get("day_of_moon")), e.date)
      assertEquals(e.words(EmtWords.Style.MOON), r.get("words").asText, e.date)
      assertEquals(r.get("words").asText.parseEmtWords, Right(e))
    for r <- section("moons_bad", 14) do
      assert(r.asText.parseEmtWords.isLeft, s"accepted: ${r.asText}")
    assertEquals(emt"2026@346".words(EmtWords.Style.MOON), "moon 13, day 11, 2026")

  test("syntax odds and ends"):
    val t = emt"2026@346.534"
    assertEquals(t.toString, "2026@346.53400")
    assertEquals(t.spoken, "five thirty-four E M T")
    assertEquals((t + 1.day).date, "2026@347")
    assertEquals((t - 500L.millidays).stamp(3), "2026@346.034")
    assertEquals((t + 250000L.microdays).timeAlone(), "784emt")
    assertEquals((t + 7L.emtDays).week, t.week + 1)
    assertEquals((t + 1.hour).since(t), Some(1.hour))
    assertEquals(Emt(9999, 0).since(Emt(0, 0)), None, "beyond FiniteDuration")
    assertEquals(Emt(9999, 0).nanosSince(Emt(0, 0)), BigInt("315538070400000000000"))
    intercept[ArithmeticException](Long.MaxValue.millidays)
    // 1 January 2027 is still week-year 2026
    assertEquals(Instant.parse("2027-01-01T00:00:00Z").emtDate, "2026@368")
    assertEquals(java.util.Date(1796906937600L).emtStamp(3), "2026@346.534")
    val List(a, b) = List(emt"2027@000", emt"2026@346.534").sorted: @unchecked
    assert(a == t && b.weekYear == 2027)
    val described = t match
      case Emt(wy, d, _) if d >= 364 => s"leap week of $wy"
      case Emt(wy, d, _)             => s"day $d of $wy"
    assertEquals(described, "day 346 of 2026")
    assertEquals(t.words(EmtWords.Style.DISPLAY), "Thursday · week 50 · Q4")
    assertEquals(Emt(2026, 370).quarterNumber, None)
    assertEquals(Emt(2026, 370).words(EmtWords.Style.DISPLAY), "Sunday · leap week")
