package com.earthmetrictime;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.earthmetrictime.EmtWords.Style;
import com.fasterxml.jackson.databind.JsonNode;
import java.math.BigInteger;
import java.time.DateTimeException;
import java.time.DayOfWeek;
import java.time.format.DateTimeParseException;
import java.util.OptionalInt;
import org.junit.jupiter.api.Test;

/** SPEC 3a (draft 6): labels, dates in words, strict reading and recurrences, from vectors.json. */
class Draft6VectorsTest {

    private static OptionalInt optional(JsonNode n) {
        return n.isNull() ? OptionalInt.empty() : OptionalInt.of(n.asInt());
    }

    @Test
    void words() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("words")) {
            int y = r.get("week_year").asInt();
            int d = (r.get("iso_week").asInt() - 1) * 7 + r.get("iso_weekday").asInt() - 1;
            EmtInstant t = EmtInstant.of(y, d);
            String at = y + " day " + d;
            assertEquals(r.get("iso_week").asInt(), t.getIsoWeek(), at);
            assertEquals(r.get("iso_weekday").asInt(), t.getIsoWeekday(), at);
            assertEquals(DayOfWeek.of(r.get("iso_weekday").asInt()), t.getDayOfWeek(), at);
            assertEquals(optional(r.get("quarter_number")), t.getQuarterNumber(), at);
            assertEquals(optional(r.get("week_of_quarter")), t.getWeekOfQuarter(), at);
            assertEquals(r.get("weekday_name").asText(), t.getWeekdayName(), at);
            assertEquals(r.get("leap_week").asBoolean(), t.isLeapWeek(), at);
            String[][] styles = {{"day", "DAY"}, {"quarter", "QUARTER"}, {"season", "SEASON"},
                    {"year", "YEAR"}, {"week", "WEEK"}, {"display", "DISPLAY"}};
            for (String[] s : styles) {
                String want = r.get(s[0]).asText();
                Style style = Style.valueOf(s[1]);
                assertEquals(want, t.toWords(style), at + " " + s[0]);
                assertEquals(want, EmtWords.format(y, d, style), at + " " + s[0]);
                if (style != Style.DISPLAY) {
                    assertEquals(t, EmtInstant.parseWords(want), want);
                    assertEquals(t, EmtWords.parse(want), want);
                }
            }
            assertEquals(r.get("quarter").asText(), t.toWords(), at);
            // "Autumn" is read as well as "Fall".
            String season = r.get("season").asText();
            if (season.contains(" Fall ")) {
                assertEquals(t, EmtInstant.parseWords(season.replace(" Fall ", " Autumn ")), season);
            }
            // The time of day is not written and reading gives the start of the day.
            assertEquals(r.get("quarter").asText(), t.plusNanos(EmtCalendar.NS_PER_DAY - 1).toWords(), at);
            rows++;
        }
        assertEquals(377, rows, "words rows");
    }

    @Test
    void wordsBad() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("words_bad")) {
            String s = r.asText();
            assertThrows(DateTimeParseException.class, () -> EmtInstant.parseWords(s), s);
            rows++;
        }
        assertEquals(17, rows, "words_bad rows");
    }

    @Test
    void recurQuarter() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("recur_quarter")) {
            long y = r.get("week_year").asLong();
            int q = r.get("quarter_number").asInt();
            int n = r.get("n").asInt();
            int wd = r.get("iso_weekday").asInt();
            int want = r.get("day").asInt();
            assertEquals(want, EmtCalendar.nthWeekdayOfQuarter(y, q, n, wd), r.toString());
            assertEquals(want, EmtCalendar.nthWeekdayOfQuarter(y, q, n, DayOfWeek.of(wd)), r.toString());
            rows++;
        }
        assertEquals(60, rows, "recur_quarter rows");
    }

    @Test
    void recurYear() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("recur_year")) {
            long y = r.get("week_year").asLong();
            int n = r.get("n").asInt();
            int wd = r.get("iso_weekday").asInt();
            int want = r.get("day").asInt();
            assertEquals(want, EmtCalendar.nthWeekdayOfYear(y, n, wd), r.toString());
            assertEquals(want, EmtCalendar.nthWeekdayOfYear(y, n, DayOfWeek.of(wd)), r.toString());
            rows++;
        }
        assertEquals(25, rows, "recur_year rows");
    }

    @Test
    void nextQuarterly() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("next_quarterly")) {
            EmtInstant after = EmtInstant.ofUnixNanos(new BigInteger(r.get("after_unix_ns").asText()));
            int n = r.get("n").asInt();
            int wd = r.get("iso_weekday").asInt();
            EmtInstant want = EmtInstant.ofUnixNanos(new BigInteger(r.get("next_unix_ns").asText()));
            assertEquals(want, after.nextQuarterly(n, wd), r.toString());
            assertEquals(want, after.nextQuarterly(n, DayOfWeek.of(wd)), r.toString());
            rows++;
        }
        assertEquals(60, rows, "next_quarterly rows");
    }

    @Test
    void specExamplesAndEdges() {
        EmtInstant t = EmtInstant.parse("2026@346.534");
        assertEquals("Thursday · week 50 · Q4", t.toWords(Style.DISPLAY));
        assertEquals("the 11th Thursday of Q4 2026", t.toWords());
        assertEquals("2026 day 346", t.toWords(Style.DAY));
        assertEquals(EmtInstant.parse("2026@094"), EmtInstant.parseWords("the 1st Thursday of Spring 2026"));
        // "every third Monday of the quarter": the same day numbers every year
        int[] want = {14, 105, 196, 287};
        for (int q = 1; q <= 4; q++) {
            assertEquals(want[q - 1], EmtCalendar.nthWeekdayOfQuarter(2031, q, 3, DayOfWeek.MONDAY));
        }
        // the last Friday of a quarter is its 13th
        assertEquals(EmtCalendar.nthWeekdayOfQuarter(2026, 2, 13, 5), EmtCalendar.nthWeekdayOfQuarter(2026, 2, -1, 5));
        assertThrows(DateTimeException.class, () -> EmtCalendar.nthWeekdayOfQuarter(2026, 1, 0, 1));
        assertThrows(DateTimeException.class, () -> EmtCalendar.nthWeekdayOfQuarter(2026, 1, 14, 1));
        assertThrows(DateTimeException.class, () -> EmtCalendar.nthWeekdayOfQuarter(2026, 5, 1, 1));
        assertThrows(DateTimeException.class, () -> EmtCalendar.nthWeekdayOfQuarter(2026, 1, 1, 8));
        assertEquals(364, EmtCalendar.nthWeekdayOfYear(2026, 53, 1)); // a long year
        assertEquals(357, EmtCalendar.nthWeekdayOfYear(2025, -1, 1)); // a short year
        assertThrows(DateTimeException.class, () -> EmtCalendar.nthWeekdayOfYear(2025, 53, 1));
        assertThrows(DateTimeException.class, () -> EmtWords.format(2025, 364, Style.DAY));
        assertThrows(DateTimeException.class, () -> EmtWords.weekdayName(0));
        assertFalse(t.isLeapWeek());
        assertTrue(EmtInstant.of(2026, 370).toWords(Style.DISPLAY).endsWith("leap week"));
        // ordinals beyond the vectors
        assertEquals("111th", EmtWords.ordinal(111));
        assertEquals("112th", EmtWords.ordinal(112));
        assertEquals("121st", EmtWords.ordinal(121));
        assertEquals("22nd", EmtWords.ordinal(22));
        assertEquals("23rd", EmtWords.ordinal(23));
        // reading is bounded and never accepts the display line
        assertThrows(DateTimeParseException.class, () -> EmtInstant.parseWords("Thursday · week 50 · Q4"));
        StringBuilder huge = new StringBuilder("the 1st Monday of ");
        for (int i = 0; i < 100_000; i++) {
            huge.append('1');
        }
        assertThrows(DateTimeParseException.class, () -> EmtInstant.parseWords(huge));
        assertThrows(DateTimeParseException.class, () -> EmtInstant.parseWords("the 1st Monday of 99999999999"));
        assertThrows(DateTimeParseException.class, () -> EmtInstant.parseWords("Monday of week 99, 2026"));
        assertEquals(EmtInstant.parse("-0001@000"), EmtInstant.parseWords("-0001 day 000"));
        assertEquals("the 1st Monday of Q1 -0001", EmtInstant.parse("-0001@000").toWords());
    }
}
