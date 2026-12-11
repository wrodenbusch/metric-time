package org.earthmetrictime;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import org.earthmetrictime.EmtDuration.Unit;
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
                // SPEC 3 (draft 2): earliest nanosecond in the interval, else the floor of its start.
                BigInteger scale = BigInteger.TEN.pow(p);
                BigInteger floor = expect.multiply(DAY).divide(scale);
                BigInteger ceil = floor.multiply(scale).equals(expect.multiply(DAY)) ? floor : floor.add(BigInteger.ONE);
                BigInteger nsBack = ceil.multiply(scale).compareTo(expect.add(BigInteger.ONE).multiply(DAY)) < 0 ? ceil : floor;
                assertEquals(nsBack.longValue(), EmtFormat.fracToNs(digits), digits);
                // format(parse(s), p) == s for every string format can produce
                assertEquals(expect.longValue(), EmtFormat.fracUnits(EmtFormat.fracToNs(digits), p), digits);
            }
            // 14 or more digits carry a nanosecond exactly, in every instant form
            for (int p = 14; p <= 18; p++) {
                assertEquals(t, EmtInstant.parse(t.formatStamp(p)));
                assertEquals(t, EmtInstant.parse(t.formatRestricted(p)));
                assertEquals(t, EmtInstant.parseUrl(t.formatUrl(p)));
                assertEquals(t, EmtInstant.parse(t.formatMjd(p)));
                assertEquals(t.getTime(), EmtTime.parse(t.formatTime(p)));
            }
            for (int p : precisions) {
                assertEquals(t.formatStamp(p), EmtInstant.parse(t.formatStamp(p)).formatStamp(p));
                assertEquals(t.formatMjd(p), EmtInstant.parse(t.formatMjd(p)).formatMjd(p));
            }
            rows++;
        }
        assertEquals(6576, rows);
    }

    /** The draft-2 `roundtrip` section: 12, 14 and 18 digits, stamps, day counts and time alone. */
    @Test
    void roundtrip() {
        assertEquals("1.0-draft7", Vectors.root().get("spec_version").asText());
        int rows = 0;
        for (JsonNode r : Vectors.root().get("roundtrip")) {
            BigInteger ns = big(r.get("unix_ns"));
            EmtInstant t = EmtInstant.ofUnixNanos(ns);
            for (int p : new int[] {12, 14, 18}) {
                String stamp = r.get("stamp" + p).asText();
                String mjd = r.get("mjd" + p).asText();
                BigInteger parsed = big(r.get("parsed" + p));
                assertEquals(stamp, t.formatStamp(p), stamp);
                assertEquals(mjd, t.formatMjd(p), mjd);
                assertEquals(parsed, EmtInstant.parse(stamp).toUnixNanos(), stamp);
                assertEquals(parsed, EmtInstant.parse(mjd).toUnixNanos(), mjd);
                assertEquals(parsed, EmtInstant.parse(stamp.replace("@", "emt")).toUnixNanos(), stamp);
                assertEquals(parsed, EmtInstant.parseUrl(stamp.replace("@", "%40")).toUnixNanos(), stamp);
                assertEquals(stamp, EmtInstant.parse(stamp).formatStamp(p), stamp);
                assertEquals(mjd, EmtInstant.parse(mjd).formatMjd(p), mjd);
                if (p >= 14) {
                    assertEquals(ns, parsed, stamp);
                }
            }
            String time18 = r.get("time18").asText();
            assertEquals(time18, t.formatTime(18), time18);
            assertEquals(t.getNsOfDay(), EmtTime.parse(time18).getNsOfDay(), time18);
            assertEquals(time18, EmtTime.parse(time18).format(18), time18);
            rows++;
        }
        assertEquals(407, rows);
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

    /** Draft 3: every `duration_ok` row parses to its nanoseconds, exactly, in both return types. */
    @Test
    void durationOk() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("duration_ok")) {
            String in = r.get("input").asText();
            BigInteger ns = big(r.get("ns"));
            assertEquals(ns, EmtDuration.parseNanos(in), in);
            Duration d = EmtDuration.parse(in);
            assertEquals(ns, EmtDuration.toNanos(d), in);
            // Written with all 18 decimals in any unit, the value parses back exactly (draft 5).
            for (Unit u : Unit.values()) {
                assertEquals(ns, EmtDuration.parseNanos(EmtDuration.formatNanos(ns, u, 18)), in + " via " + u);
            }
            rows++;
        }
        assertEquals(27, rows);
    }

    @Test
    void durationBad() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("duration_bad")) {
            String in = r.asText();
            assertThrows(DateTimeParseException.class, () -> EmtDuration.parseNanos(in), "should reject: " + in);
            assertThrows(DateTimeParseException.class, () -> EmtDuration.parse(in), "should reject: " + in);
            rows++;
        }
        assertEquals(26, rows);
        assertThrows(NullPointerException.class, () -> EmtDuration.parseNanos(null));
        assertThrows(DateTimeParseException.class, () -> EmtDuration.parseNanos("1d\n"));
        assertThrows(DateTimeParseException.class, () -> EmtDuration.parseNanos("\u0661d"), "ASCII digits only");
        assertThrows(DateTimeParseException.class, () -> EmtDuration.parseNanos("1\u03BCd"), "Greek mu is not the micro sign");
        // Too large for java.time.Duration, still exact as nanoseconds.
        String huge = "99999999999999999999999999d";
        assertEquals(new BigInteger("99999999999999999999999999").multiply(DAY), EmtDuration.parseNanos(huge));
        assertThrows(DateTimeParseException.class, () -> EmtDuration.parse(huge));
    }

    /** Draft 5: durations parse by the earliest rule on the magnitude, so written forms round-trip. */
    @Test
    void durationRoundtrip() {
        int rows = 0;
        Object[][] forms = {{"d18", Unit.DAYS, 18}, {"d14", Unit.DAYS, 14}, {"md15", Unit.MILLIDAYS, 15},
            {"ud12", Unit.MICRODAYS, 12}, {"d6", Unit.DAYS, 6}};
        for (JsonNode r : Vectors.root().get("duration_roundtrip")) {
            BigInteger ns = big(r.get("ns"));
            for (Object[] f : forms) {
                String key = (String) f[0];
                Unit unit = (Unit) f[1];
                int p = (Integer) f[2];
                String text = r.get(key).asText();
                BigInteger parsed = big(r.get("parsed_" + key));
                assertEquals(text, EmtDuration.formatNanos(ns, unit, p), key + " of " + ns);
                assertEquals(parsed, EmtDuration.parseNanos(text), text);
                assertEquals(parsed, EmtDuration.toNanos(EmtDuration.parse(text)), text);
                assertEquals(text, EmtDuration.formatNanos(EmtDuration.parseNanos(text), unit, p), "format(parse) " + text);
                if (!key.equals("d6")) {
                    assertEquals(ns, parsed, key + " carries the nanoseconds exactly");
                }
            }
            rows++;
        }
        assertEquals(200, rows);
        assertEquals(BigInteger.ONE, EmtDuration.parseNanos("0.00000000000001d"));
        assertEquals(BigInteger.ONE.negate(), EmtDuration.parseNanos("-0.00000000000001d"));
        assertEquals(BigInteger.ZERO, EmtDuration.parseNanos("0.000000000000000001d"), "no nanosecond inside: truncated");
    }

    /** Draft 4: the spoken English form, all 1000 millidays. */
    @Test
    void spoken() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("spoken")) {
            int md = r.get("millidays").asInt();
            String text = r.get("text").asText();
            assertEquals(text, EmtTime.spoken(md));
            assertEquals(text, EmtTime.ofNsOfDay(md * 86_400_000_000L).toSpoken());
            assertEquals(text, EmtTime.ofNsOfDay(md * 86_400_000_000L + 86_399_999_999L).toSpoken(), "truncated, not rounded");
            assertEquals(text, EmtInstant.of(2026, 346, md * 86_400_000_000L + 1).toSpoken());
            rows++;
        }
        assertEquals(1000, rows);
        assertThrows(IllegalArgumentException.class, () -> EmtTime.spoken(-1));
        assertThrows(IllegalArgumentException.class, () -> EmtTime.spoken(1000));
    }

    /** format then parse on the `durations` section: every written form parses, truncated toward zero. */
    @Test
    void durationsFormatThenParse() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("durations")) {
            BigInteger ns = big(r.get("ns"));
            for (String key : new String[] {"d3", "d6", "md1", "md0", "ud0"}) {
                String text = r.get(key).asText();
                BigInteger back = EmtDuration.parseNanos(text);
                assertTrue(back.abs().compareTo(ns.abs()) <= 0, text);
                assertTrue(back.signum() == 0 || back.signum() == ns.signum(), text);
                // parse(format(parse(s))) is stable: the written form names that value exactly.
                Unit u = key.startsWith("md") ? Unit.MILLIDAYS : key.startsWith("ud") ? Unit.MICRODAYS : Unit.DAYS;
                int p = Integer.parseInt(key.replaceAll("[a-z]", ""));
                assertEquals(text.startsWith("-0.000") || text.equals("-0md") ? text.substring(1) : text,
                        EmtDuration.formatNanos(back, u, p), text);
            }
            // 14 or more decimals of a day carry the nanoseconds exactly (draft 5).
            assertEquals(ns, EmtDuration.parseNanos(EmtDuration.formatNanos(ns, Unit.DAYS, 14)));
            assertEquals(ns, EmtDuration.parseNanos(EmtDuration.formatNanos(ns, Unit.DAYS, 18)));
            rows++;
        }
        assertEquals(9, rows);
    }
}
