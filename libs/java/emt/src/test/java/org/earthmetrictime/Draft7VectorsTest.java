package org.earthmetrictime;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

import com.fasterxml.jackson.databind.JsonNode;
import java.math.BigInteger;
import java.time.Duration;
import java.time.format.DateTimeParseException;
import java.util.OptionalInt;
import org.earthmetrictime.EmtDuration.Unit;
import org.earthmetrictime.EmtDuration.WordStyle;
import org.earthmetrictime.EmtWords.Style;
import org.junit.jupiter.api.Test;

/** SPEC 3b and the moons of 3a (draft 7), from vectors.json, every row. */
class Draft7VectorsTest {

    private static BigInteger big(JsonNode n) {
        return new BigInteger(n.asText());
    }

    @Test
    void units() {
        Duration[] constants = {EmtDuration.DAY, EmtDuration.DECIDAY, EmtDuration.CENTIDAY,
            EmtDuration.MILLIDAY, EmtDuration.MICRODAY};
        int rows = 0;
        for (JsonNode r : Vectors.root().get("units")) {
            Unit u = Unit.values()[rows];
            assertEquals(r.get("symbol").asText(), u.suffix(), r.toString());
            assertEquals(big(r.get("ns")), BigInteger.valueOf(u.nanos()), r.toString());
            assertEquals(big(r.get("ns")), EmtDuration.toNanos(constants[rows]), r.get("name").asText());
            assertEquals(constants[rows], u.duration());
            assertEquals(u, Unit.ofSuffix(r.get("symbol").asText()));
            assertEquals(r.get("name").asText() + "S", u.name());
            rows++;
        }
        assertEquals(5, rows, "units rows");
        assertEquals(EmtDuration.DECIDAY, EmtDuration.ofDecidays(1));
        assertEquals(EmtDuration.CENTIDAY.multipliedBy(2), EmtDuration.ofCentidays(2));
        assertEquals(Unit.MICRODAYS, Unit.ofSuffix("µd"));
    }

    @Test
    void durationUnits() {
        String[][] forms = {{"dd0", "DECIDAYS", "0"}, {"dd3", "DECIDAYS", "3"}, {"dd13", "DECIDAYS", "13"},
            {"cd0", "CENTIDAYS", "0"}, {"cd2", "CENTIDAYS", "2"}, {"cd12", "CENTIDAYS", "12"}};
        int rows = 0;
        for (JsonNode r : Vectors.root().get("duration_units")) {
            BigInteger ns = big(r.get("ns"));
            for (String[] f : forms) {
                Unit u = Unit.valueOf(f[1]);
                int p = Integer.parseInt(f[2]);
                String want = r.get(f[0]).asText();
                assertEquals(want, EmtDuration.formatNanos(ns, u, p), ns + " " + f[0]);
                assertEquals(big(r.get("parsed_" + f[0])), EmtDuration.parseNanos(want), want);
                if (ns.bitLength() < 63) {
                    assertEquals(want, EmtDuration.format(Duration.ofNanos(ns.longValue()), u, p), want);
                }
            }
            rows++;
        }
        assertEquals(52, rows, "duration_units rows");
    }

    @Test
    void durationWords() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("duration_words")) {
            BigInteger ns = big(r.get("ns"));
            assertEquals(r.get("auto_short").asText(), EmtDuration.formatWordsNanos(ns, null, WordStyle.SHORT, 0));
            assertEquals(r.get("auto_formal").asText(), EmtDuration.formatWordsNanos(ns, null, WordStyle.FORMAL, 0));
            if (ns.bitLength() < 63) {
                Duration d = Duration.ofNanos(ns.longValue());
                assertEquals(r.get("auto_short").asText(), EmtDuration.formatWords(d));
                assertEquals(r.get("auto_formal").asText(), EmtDuration.formatWords(d, WordStyle.FORMAL));
            }
            String[][] forms = {{"cd0", "CENTIDAYS", "0"}, {"cd2", "CENTIDAYS", "2"}, {"dd1", "DECIDAYS", "1"},
                {"d3", "DAYS", "3"}, {"md0", "MILLIDAYS", "0"}, {"ud0", "MICRODAYS", "0"}};
            for (String[] f : forms) {
                for (WordStyle style : WordStyle.values()) {
                    String key = style.name().toLowerCase(java.util.Locale.ROOT) + "_" + f[0];
                    String want = r.get(key).asText();
                    assertEquals(want, EmtDuration.formatWordsNanos(ns, Unit.valueOf(f[1]), style, Integer.parseInt(f[2])),
                            ns + " " + key);
                    // what is written reads back as what the symbol form reads back as
                    String symbol = EmtDuration.formatNanos(ns, Unit.valueOf(f[1]), Integer.parseInt(f[2]));
                    assertEquals(EmtDuration.parseNanos(symbol), EmtDuration.parseWordsNanos(want), want);
                }
            }
            rows++;
        }
        assertEquals(50, rows, "duration_words rows");
    }

    @Test
    void durationWordsOk() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("duration_words_ok")) {
            String in = r.get("input").asText();
            assertEquals(big(r.get("ns")), EmtDuration.parseWordsNanos(in), in);
            assertEquals(big(r.get("ns")), EmtDuration.toNanos(EmtDuration.parseWords(in)), in);
            rows++;
        }
        assertEquals(19, rows, "duration_words_ok rows");
    }

    @Test
    void durationWordsBad() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("duration_words_bad")) {
            String in = r.asText();
            assertThrows(DateTimeParseException.class, () -> EmtDuration.parseWordsNanos(in), in);
            assertThrows(DateTimeParseException.class, () -> EmtDuration.parseWords(in), in);
            rows++;
        }
        assertEquals(24, rows, "duration_words_bad rows");
    }

    @Test
    void moons() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("moons")) {
            EmtInstant t = EmtInstant.of(r.get("week_year").asInt(), r.get("day").asInt());
            String at = t.formatDate();
            OptionalInt moon = r.get("moon").isNull() ? OptionalInt.empty() : OptionalInt.of(r.get("moon").asInt());
            OptionalInt dom = r.get("day_of_moon").isNull()
                    ? OptionalInt.empty() : OptionalInt.of(r.get("day_of_moon").asInt());
            assertEquals(moon, t.getMoon(), at);
            assertEquals(dom, t.getDayOfMoon(), at);
            assertEquals(r.get("words").asText(), t.toWords(Style.MOON), at);
            assertEquals(t, EmtInstant.parseWords(r.get("words").asText()), at);
            rows++;
        }
        assertEquals(377, rows, "moons rows");
        assertEquals("moon 13, day 11, 2026", EmtInstant.parse("2026@346").toWords(Style.MOON));
        assertEquals("moon 4, day 11, 2026", EmtInstant.parse("2026@094").toWords(Style.MOON));
    }

    @Test
    void moonsBad() {
        int rows = 0;
        for (JsonNode r : Vectors.root().get("moons_bad")) {
            String in = r.asText();
            assertThrows(DateTimeParseException.class, () -> EmtInstant.parseWords(in), in);
            rows++;
        }
        assertEquals(14, rows, "moons_bad rows");
    }
}
