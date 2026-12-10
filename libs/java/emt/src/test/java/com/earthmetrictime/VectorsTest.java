package com.earthmetrictime;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.earthmetrictime.EmtDuration.Unit;
import com.fasterxml.jackson.databind.JsonNode;
import java.math.BigInteger;
import java.time.DateTimeException;
import java.time.Duration;
import java.time.format.DateTimeParseException;
import org.junit.jupiter.api.Test;

/** Every case of vectors/vectors.json, with the row counts asserted so nothing is silently skipped. */
class VectorsTest {

    private static final BigInteger DAY = BigInteger.valueOf(EmtCalendar.NS_PER_DAY);

    private static BigInteger big(JsonNode n) {
        return new BigInteger(n.asText());
    }

    @Test
    void instantsFieldForField() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("instants")) {
            BigInteger ns = big(r.get("unix_ns"));
            EmtInstant t = EmtInstant.ofUnixNanos(ns);
            String at = "unix_ns " + ns;
            assertEquals(ns, t.toUnixNanos(), at);
            assertEquals(r.get("week_year").asInt(), t.getWeekYear(), at);
            assertEquals(r.get("day").asInt(), t.getDay(), at);
            assertEquals(r.get("ns_of_day").asLong(), t.getNsOfDay(), at);
            assertEquals(r.get("weekday").asInt(), t.getWeekday(), at);
            assertEquals(r.get("week").asInt(), t.getWeek(), at);
            assertEquals(r.get("quarter").asInt(), t.getQuarter(), at);
            assertEquals(r.get("leap_week").asBoolean(), t.isLeapWeek(), at);
            assertEquals(r.get("long_year").asBoolean(), t.isLongYear(), at);
            assertEquals(r.get("mjd_day").asLong(), t.getMjdDay(), at);
            assertEquals(r.get("date").asText(), t.formatDate(), at);
            assertEquals(r.get("date").asText(), t.formatStamp(0), at);
            assertEquals(r.get("stamp3").asText(), t.formatStamp(3), at);
            assertEquals(r.get("stamp5").asText(), t.formatStamp(5), at);
            assertEquals(r.get("stamp5").asText(), t.formatStamp(), at);
            assertEquals(r.get("stamp5").asText(), t.toString(), at);
            assertEquals(r.get("stamp9").asText(), t.formatStamp(9), at);
            assertEquals(r.get("restricted3").asText(), t.formatRestricted(3), at);
            assertEquals(r.get("url3").asText(), t.formatUrl(3), at);
            assertEquals(r.get("short3").asText(), t.formatShort(3), at);
            assertEquals(r.get("time3").asText(), t.formatTime(3), at);
            assertEquals(r.get("time3").asText(), t.formatTime(), at);
            assertEquals(r.get("time5").asText(), t.formatTime(5), at);
            assertEquals(r.get("time5").asText(), t.getTime().toString(), at);
            assertEquals(r.get("clock3").asText(), t.formatClock(3), at);
            assertEquals(r.get("clock5").asText(), t.formatClock(5), at);
            assertEquals(r.get("mjd0").asText(), t.formatMjd(0), at);
            assertEquals(r.get("mjd3").asText(), t.formatMjd(3), at);
            assertEquals(r.get("mjd5").asText(), t.formatMjd(5), at);
            assertEquals(r.get("mjd5").asText(), t.formatMjd(), at);

            // Construction from the fields gives the same instant back.
            assertEquals(t, EmtInstant.of(t.getWeekYear(), t.getDay(), t.getNsOfDay()), at);
            rows++;
        }
        assertEquals(6576, rows, "instants rows");
    }

    /** SPEC 3: parse(format(t, p)) <= t < parse(format(t, p)) + 10^-p day, for every row and form. */
    @Test
    void parseOfFormatNamesTheContainingInterval() {
        int rows = 0;
        int[] precisions = {0, 1, 3, 5, 9, 14, 18};
        for (JsonNode r : Vectors.root().get("instants")) {
            BigInteger ns = big(r.get("unix_ns"));
            EmtInstant t = EmtInstant.ofUnixNanos(ns);
            for (int p : precisions) {
                BigInteger width = DAY.divide(BigInteger.TEN.pow(Math.min(p, 13))); // an upper bound on 10^-p day
                String[] forms = {t.formatStamp(p), t.formatRestricted(p), t.formatMjd(p), t.formatUrl(p)};
                for (int i = 0; i < forms.length; i++) {
                    EmtInstant back = i == 3 ? EmtInstant.parseUrl(forms[i]) : EmtInstant.parse(forms[i]);
                    BigInteger b = back.toUnixNanos();
                    assertTrue(b.compareTo(ns) <= 0, forms[i]);
                    assertTrue(ns.compareTo(b.add(width.max(BigInteger.ONE))) < 0, forms[i]);
                    if (p == 0) {
                        assertEquals(t.atStartOfDay(), back, forms[i]);
                    }
                }
            }
            // Reference check of the fraction arithmetic against BigInteger, all 18 precisions.
            for (int p = 1; p <= 18; p++) {
                BigInteger expect = BigInteger.valueOf(t.getNsOfDay()).multiply(BigInteger.TEN.pow(p)).divide(DAY);
                assertEquals(expect.longValue(), EmtFormat.fracUnits(t.getNsOfDay(), p));
                String digits = String.format("%0" + p + "d", expect);
                BigInteger nsBack = expect.multiply(DAY).divide(BigInteger.TEN.pow(p));
                assertEquals(nsBack.longValue(), EmtFormat.fracToNs(digits), digits);
            }
            rows++;
        }
        assertEquals(6576, rows);
    }

    @Test
    void parseOk() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("parse_ok")) {
            assertEquals(big(r.get("unix_ns")), EmtInstant.parse(r.get("input").asText()).toUnixNanos(),
                    r.get("input").asText());
            rows++;
        }
        assertEquals(29, rows);
    }

    @Test
    void parseBad() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("parse_bad")) {
            String s = r.asText();
            assertThrows(DateTimeParseException.class, () -> EmtInstant.parse(s), "should reject: " + s);
            rows++;
        }
        assertEquals(41, rows);
    }

    @Test
    void parseUrlOk() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("parse_url_ok")) {
            assertEquals(big(r.get("unix_ns")), EmtInstant.parseUrl(r.get("input").asText()).toUnixNanos());
            rows++;
        }
        assertEquals(3, rows);
        // Only the first %40 is decoded.
        assertThrows(DateTimeParseException.class, () -> EmtInstant.parseUrl("2026%40%40346"));
        assertThrows(DateTimeParseException.class, () -> EmtInstant.parseUrl("2026%2540346"));
    }

    @Test
    void timeOk() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("time_ok")) {
            assertEquals(r.get("ns_of_day").asLong(), EmtTime.parse(r.get("input").asText()).getNsOfDay(),
                    r.get("input").asText());
            rows++;
        }
        assertEquals(9, rows);
    }

    @Test
    void timeBad() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("time_bad")) {
            String s = r.asText();
            assertThrows(DateTimeParseException.class, () -> EmtTime.parse(s), "should reject: " + s);
            rows++;
        }
        assertEquals(17, rows);
    }

    @Test
    void years() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("years")) {
            int y = r.get("week_year").asInt();
            assertEquals(r.get("start_unix_day").asLong(), EmtCalendar.yearStart(y), "start of " + y);
            assertEquals(r.get("length").asInt(), EmtCalendar.yearLength(y), "length of " + y);
            assertEquals(r.get("length").asInt() == 371, EmtCalendar.isLongYear(y));
            EmtInstant first = EmtInstant.of(y, 0);
            assertEquals(r.get("start_unix_day").asLong(), first.getUnixDay());
            assertEquals(0, first.getWeekday(), "year starts on a Monday");
            assertEquals(r.get("length").asInt(), first.getYearLength());
            EmtInstant last = EmtInstant.of(y, r.get("length").asInt() - 1);
            assertEquals(y, last.getWeekYear());
            assertEquals(y + 1, last.plusDays(1).getWeekYear());
            assertEquals(0, last.plusDays(1).getDay());
            int len = r.get("length").asInt();
            assertThrows(DateTimeException.class, () -> EmtInstant.of(y, len));
            rows++;
        }
        assertEquals(863, rows);
    }

    @Test
    void plusYears() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("plus_years")) {
            long ns = 46_137_600_000_000L;
            EmtInstant t = EmtInstant.of(r.get("week_year").asInt(), r.get("day").asInt(), ns);
            long n = r.get("years").asLong();
            EmtInstant u = t.plusYears(n);
            assertEquals(r.get("result_week_year").asInt(), u.getWeekYear());
            assertEquals(r.get("result_day").asInt(), u.getDay());
            assertEquals(ns, u.getNsOfDay(), "time of day is kept");
            assertEquals(u, t.plusYears(n, YearOverflow.CLAMP));
            if (r.get("clamped").asBoolean()) {
                assertThrows(DateTimeException.class, () -> t.plusYears(n, YearOverflow.ERROR));
            } else {
                assertEquals(u, t.plusYears(n, YearOverflow.ERROR));
            }
            rows++;
        }
        assertEquals(9, rows);
    }

    @Test
    void durations() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("durations")) {
            long ns = r.get("ns").asLong();
            Duration d = Duration.ofNanos(ns);
            assertEquals(r.get("d3").asText(), EmtDuration.format(d, Unit.DAYS, 3));
            assertEquals(r.get("d3").asText(), EmtDuration.format(d));
            assertEquals(r.get("d6").asText(), EmtDuration.format(d, Unit.DAYS, 6));
            assertEquals(r.get("md1").asText(), EmtDuration.format(d, Unit.MILLIDAYS, 1));
            assertEquals(r.get("md0").asText(), EmtDuration.format(d, Unit.MILLIDAYS, 0));
            assertEquals(r.get("ud0").asText(), EmtDuration.format(d, Unit.MICRODAYS, 0));
            assertEquals(r.get("ud0").asText(), EmtDuration.formatNanos(ns, Unit.MICRODAYS, 0));
            assertEquals(BigInteger.valueOf(ns), EmtDuration.toNanos(d));
            rows++;
        }
        assertEquals(9, rows);
        assertFalse(EmtDuration.format(Duration.ofNanos(-1)).startsWith("-"), "no negative zero");
    }
}
