package org.earthmetrictime;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.math.BigInteger;
import java.time.Instant;
import java.time.format.DateTimeParseException;
import org.junit.jupiter.api.Test;

/** Regression tests for the 2026-12-10 pre-release review. */
class ReviewFixesTest {

    private static String digits(int n) {
        StringBuilder sb = new StringBuilder(n);
        for (int i = 0; i < n; i++) {
            sb.append('7');
        }
        return sb.toString();
    }

    /** Should-fix 6: a long run of integer digits is refused at once instead of converted. */
    @Test
    void durationIntegerDigitsAreCapped() {
        String thirty = digits(EmtDuration.MAX_INTEGER_DIGITS);
        assertEquals(new BigInteger(thirty).multiply(BigInteger.valueOf(EmtCalendar.NS_PER_DAY)),
                EmtDuration.parseNanos(thirty + "d"));
        assertEquals(new BigInteger("-" + thirty).multiply(BigInteger.valueOf(EmtCalendar.NS_PER_DAY)),
                EmtDuration.parseNanos("-" + thirty + ".000000000000000000d"));
        assertThrows(DateTimeParseException.class, () -> EmtDuration.parseNanos(thirty + "7d"));
        String huge = digits(2_000_000) + "d";
        long start = System.nanoTime();
        assertThrows(DateTimeParseException.class, () -> EmtDuration.parseNanos(huge));
        assertThrows(DateTimeParseException.class, () -> EmtDuration.parse(huge));
        assertTrue(System.nanoTime() - start < 1_000_000_000L, "took too long");
    }

    /** Should-fix 8: the java.sql.Date / java.sql.Time path (their toInstant() throws). */
    @Test
    void sqlDateAndTimeAdapters() {
        long millis = 1_796_906_937_600L; // 2026@346.534
        assertEquals(EmtInstant.parse("2026@346.534"), EmtInstant.of(new java.sql.Date(millis)));
        assertEquals(EmtInstant.parse("2026@346.534"), EmtInstant.of(new java.sql.Time(millis)));
        java.sql.Timestamp ts = java.sql.Timestamp.from(Instant.ofEpochSecond(1_796_906_937L, 600_000_123L));
        assertEquals(EmtInstant.ofEpochSecond(1_796_906_937L, 600_000_123L), EmtInstant.of(ts)); // nanos kept
        assertEquals(EmtInstant.ofEpochMilli(-1), EmtInstant.of(new java.sql.Date(-1)));
    }

    /** The same guard on the core parsers: over-long input is refused before matching. */
    @Test
    void parsersRefuseOverLongInput() {
        String longYear = digits(1_000_000) + "@000";
        assertThrows(DateTimeParseException.class, () -> EmtInstant.parse(longYear));
        assertThrows(DateTimeParseException.class, () -> EmtInstant.parse("mjd" + digits(1_000_000)));
        assertThrows(DateTimeParseException.class, () -> EmtInstant.parseUrl(digits(1_000_000) + "%40000"));
        assertThrows(DateTimeParseException.class, () -> EmtTime.parse("534." + digits(1_000_000) + "emt"));
        // the longest valid strings still parse
        assertEquals(EmtInstant.parse("1000000000@000"), EmtInstant.parse("1000000000@000.000000000000000000"));
        EmtInstant.parse("MJD -365000000000.999999999999999999".replace("365000000000", "36500000000"));
    }
}
