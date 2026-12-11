package org.earthmetrictime;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fasterxml.jackson.databind.JsonNode;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.ObjectInputStream;
import java.io.ObjectOutputStream;
import java.math.BigInteger;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.DateTimeException;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.time.ZonedDateTime;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoField;
import java.time.temporal.ChronoUnit;
import java.time.temporal.IsoFields;
import java.time.temporal.TemporalQueries;
import java.util.Date;
import org.junit.jupiter.api.Test;

/** Adapters to java.time, java.util.Date and java.sql.Timestamp, over every vector instant. */
class AdapterTest {

    private static final BigInteger NANOS_PER_SECOND = BigInteger.valueOf(1_000_000_000L);
    private static final BigInteger NANOS_PER_MILLI = BigInteger.valueOf(1_000_000L);

    private static BigInteger floorDiv(BigInteger a, BigInteger b) {
        BigInteger[] qr = a.divideAndRemainder(b);
        return qr[1].signum() < 0 ? qr[0].subtract(BigInteger.ONE) : qr[0];
    }

    @Test
    void javaTimeRoundTripsAndAgreesOnEveryVectorInstant() {
        int rows = 0;
        int dateRows = 0;
        ZoneId tokyo = ZoneId.of("Asia/Tokyo");
        for (JsonNode r : Vectors.root().get("instants")) {
            BigInteger ns = new BigInteger(r.get("unix_ns").asText());
            Instant i = Instant.ofEpochSecond(floorDiv(ns, NANOS_PER_SECOND).longValueExact(),
                    ns.mod(NANOS_PER_SECOND).longValueExact());
            EmtInstant t = EmtInstant.of(i);
            String at = "unix_ns " + ns;
            assertEquals(ns, t.toUnixNanos(), at);
            assertEquals(r.get("stamp9").asText(), t.formatStamp(9), at);

            // Instant, OffsetDateTime, ZonedDateTime: exact both ways, whatever the zone.
            assertEquals(i, t.toInstant(), at);
            assertEquals(t, EmtInstant.of(t.toOffsetDateTime()), at);
            assertEquals(ZoneOffset.UTC, t.toOffsetDateTime().getOffset());
            assertEquals(t, EmtInstant.of(t.toZonedDateTime()), at);
            assertEquals(t, EmtInstant.of(i.atZone(tokyo)), at);
            assertEquals(t, EmtInstant.of(i.atOffset(ZoneOffset.ofHoursMinutes(-9, -30))), at);

            // TemporalAccessor / TemporalQuery integration.
            assertEquals(i, Instant.from(t), at);
            assertEquals(t.toOffsetDateTime(), OffsetDateTime.from(t), at);
            assertEquals(t.toZonedDateTime(), ZonedDateTime.from(t), at);
            assertEquals(t.toUtcLocalDate(), LocalDate.from(t), at);
            assertEquals(t, i.atZone(tokyo).query(EmtInstant::from), at);
            assertEquals(t, EmtInstant.from(i), at);
            assertEquals(t.getNsOfDay(), t.getLong(ChronoField.NANO_OF_DAY), at);
            assertEquals(t.getUnixDay(), t.getLong(ChronoField.EPOCH_DAY), at);

            // java.time is an independent oracle for the ISO week calendar.
            LocalDate utc = t.toUtcLocalDate();
            assertEquals(utc.get(IsoFields.WEEK_BASED_YEAR), t.getWeekYear(), at);
            assertEquals(utc.get(IsoFields.WEEK_OF_WEEK_BASED_YEAR), t.getWeek() + 1, at);
            assertEquals(utc.getDayOfWeek().getValue(), t.getWeekday() + 1, at);
            assertEquals(t.getWeekYear(), t.get(IsoFields.WEEK_BASED_YEAR), at);
            assertEquals(t.getWeek() + 1, t.get(IsoFields.WEEK_OF_WEEK_BASED_YEAR), at);
            assertEquals(t.getWeekday() + 1, t.get(ChronoField.DAY_OF_WEEK), at);
            assertEquals(t.getDay(), (t.getWeek()) * 7 + t.getWeekday(), at);
            assertEquals(t.getMjdDay(), utc.getLong(java.time.temporal.JulianFields.MODIFIED_JULIAN_DAY), at);
            assertEquals(t.getNsOfDay(), t.toOffsetDateTime().toLocalTime().toNanoOfDay(), at);
            assertEquals(t.getTime(), EmtTime.ofUtc(t.toOffsetDateTime().toLocalTime()), at);

            // LocalDate is a UTC day: the start of the day, and back.
            assertEquals(t.atStartOfDay(), EmtInstant.ofUtcDay(utc), at);
            assertEquals(r.get("date").asText(), EmtInstant.ofUtcDay(utc).formatDate(), at);
            assertEquals(t.atStartOfDay(), EmtInstant.ofMjdDay(r.get("mjd_day").asLong()), at);

            // java.sql.Timestamp carries nanoseconds: exact. java.util.Date floors to the millisecond.
            // (All vector instants are within the range of a long of milliseconds.)
            Timestamp ts = EmtSql.toTimestamp(t);
            assertEquals(t, EmtSql.toEmt(ts), at);
            assertEquals(t, EmtInstant.of((Date) ts), at);
            long ms = floorDiv(ns, NANOS_PER_MILLI).longValueExact();
            assertEquals(ms, t.toEpochMilli(), at);
            Date date = t.toDate();
            assertEquals(ms, date.getTime(), at);
            EmtInstant viaDate = EmtInstant.of(date);
            assertEquals(EmtInstant.ofEpochMilli(ms), viaDate, at);
            assertTrue(viaDate.compareTo(t) <= 0 && t.until(viaDate).abs().toNanos() < 1_000_000L, at);
            dateRows++;
            rows++;
        }
        assertEquals(6576, rows);
        assertEquals(6576, dateRows);
    }

    @Test
    void temporalAccessorDoesNotExposeAGregorianYearOrMonths() {
        EmtInstant t = EmtInstant.parse("2026@368"); // 1 January 2027
        assertEquals(LocalDate.of(2027, 1, 1), t.toUtcLocalDate());
        assertEquals(2026, t.getWeekYear());
        assertFalse(t.isSupported(ChronoField.YEAR));
        assertFalse(t.isSupported(ChronoField.MONTH_OF_YEAR));
        assertFalse(t.isSupported(ChronoField.DAY_OF_YEAR));
        assertFalse(t.isSupported(ChronoField.DAY_OF_MONTH));
        assertThrows(DateTimeException.class, () -> t.getLong(ChronoField.YEAR));
        assertEquals(ChronoUnit.NANOS, t.query(TemporalQueries.precision()));
        assertEquals(ZoneOffset.UTC, t.query(TemporalQueries.offset()));
        assertEquals("2027-01-01T00:00:00Z", DateTimeFormatter.ISO_INSTANT.format(t));
        assertSame(t, EmtInstant.from(t));
        // Objects without an instant are refused rather than silently assumed to be UTC.
        assertThrows(DateTimeException.class, () -> EmtInstant.from(LocalDate.of(2027, 1, 1)));
        assertThrows(DateTimeException.class, () -> EmtInstant.from(LocalDateTime.of(2027, 1, 1, 0, 0)));
    }

    @Test
    void arithmetic() {
        EmtInstant t = EmtInstant.parse("2026@346.534");
        assertEquals("2026@347.534", t.plusDays(1).formatStamp(3));
        assertEquals("2026@345.534", t.plusDays(-1).formatStamp(3));
        assertEquals("2026@353.534", t.plusWeeks(1).formatStamp(3));
        assertEquals("2026@346.535", t.plusMillidays(1).formatStamp(3));
        assertEquals("2026@346.596", t.plus(EmtDuration.ofMillidays(62)).formatStamp(3));
        assertEquals("2026@346.5345", t.plus(EmtDuration.ofMicrodays(500)).formatStamp(4));
        assertEquals("2026@346.534", t.plus(EmtDuration.ofDays(3)).minus(Duration.ofDays(3)).formatStamp(3));
        assertEquals(t.getUnixDay() * 86_400_000_000_000L + t.getNsOfDay() + 1, t.plusNanos(1).toUnixNanosExact());
        assertEquals("2026@346", t.atStartOfDay().formatStamp(0));
        assertEquals("2026@346.250", t.with(EmtTime.parse("250emt")).formatStamp(3));
        assertEquals(EmtDuration.ofDays(7), t.until(t.plusWeeks(1)));
        assertEquals("7.000d", EmtDuration.format(t.until(t.plusWeeks(1))));
        assertTrue(t.isBefore(t.plusNanos(1)) && t.plusNanos(1).isAfter(t) && t.compareTo(t.plusNanos(1)) < 0);
        assertEquals(t, EmtInstant.parse("2026emt346.534"));
        assertEquals(t.hashCode(), EmtInstant.parse("mjd61384.534").hashCode());
        assertNotEquals(t, t.plusNanos(1));
        // Year arithmetic crosses the 2026 leap week correctly, both ways.
        assertEquals("2027@363.534", EmtInstant.parse("2026@370.534").plusYears(1).formatStamp(3));
        assertEquals("2025@363.534", EmtInstant.parse("2026@370.534").plusYears(-1).formatStamp(3));
        assertThrows(DateTimeException.class,
                () -> EmtInstant.parse("2026@364").plusYears(1, YearOverflow.ERROR));
        // Milliday accessor truncates.
        assertEquals(534, t.getMilliday());
        assertEquals(999, EmtInstant.parse("2026@346.999999999999999999").getMilliday());
    }

    @Test
    void precisionArgumentsAreChecked() {
        EmtInstant t = EmtInstant.UNIX_EPOCH;
        assertEquals("1970@003.00000", t.toString());
        assertEquals("1970@003.000000000000000000", t.formatStamp(18));
        assertThrows(IllegalArgumentException.class, () -> t.formatStamp(19));
        assertThrows(IllegalArgumentException.class, () -> t.formatStamp(-1));
        assertThrows(IllegalArgumentException.class, () -> t.formatTime(2));
        assertThrows(IllegalArgumentException.class, () -> t.formatClock(0));
        assertThrows(IllegalArgumentException.class, () -> t.formatMjd(19));
        assertEquals("000 EMT", t.getTime().formatProse(3));
        assertEquals("534.12 EMT", EmtTime.parse("534.12emt").formatProse(5));
        assertEquals(".534", EmtTime.parse("534emt").formatClock(3));
        assertEquals(LocalTime.of(12, 0), EmtTime.parse("500emt").toUtcLocalTime());
        assertThrows(DateTimeException.class, () -> EmtTime.ofNsOfDay(EmtCalendar.NS_PER_DAY));
        assertThrows(DateTimeException.class, () -> EmtInstant.of(2026, 0, -1));
    }

    @Test
    void rangeIsThatOfInstant() {
        EmtInstant max = EmtInstant.of(Instant.MAX);
        EmtInstant min = EmtInstant.of(Instant.MIN);
        assertEquals(Instant.MAX, EmtInstant.parse(max.formatStamp(0)).plusNanos(max.getNsOfDay()).toInstant());
        assertEquals(Instant.MIN, EmtInstant.parse(min.formatStamp(0)).plusNanos(min.getNsOfDay()).toInstant());
        assertEquals(max, EmtInstant.ofUnixNanos(max.toUnixNanos()));
        assertEquals(min, EmtInstant.ofUnixNanos(min.toUnixNanos()));
        assertThrows(DateTimeException.class, () -> EmtInstant.ofUnixNanos(max.toUnixNanos().add(BigInteger.ONE)));
        assertThrows(DateTimeException.class, () -> EmtInstant.parse("99999999999@000"));
        assertThrows(DateTimeException.class, () -> EmtInstant.parse("2000000000@000"));
        assertThrows(DateTimeException.class, () -> EmtInstant.parse("mjd9999999999999"));
        assertThrows(DateTimeException.class, () -> EmtInstant.parse("mjd999999999999"));
        assertThrows(ArithmeticException.class, max::toUnixNanosExact);
        assertEquals(1L, EmtInstant.ofUnixNanos(1L).toUnixNanosExact());
        assertEquals(-1L, EmtInstant.ofUnixNanos(-1L).toUnixNanosExact());
        assertEquals("1970@002.99999", EmtInstant.ofUnixNanos(-1L).toString());
    }

    @Test
    void nowReadsTheClockWithoutChangingIt() {
        Clock fixed = Clock.fixed(Instant.parse("2026-12-10T12:48:57.600Z"), ZoneId.of("America/Chicago"));
        assertEquals("2026@346.534", EmtInstant.now(fixed).formatStamp(3));
        EmtInstant before = EmtInstant.of(Instant.now());
        EmtInstant now = EmtInstant.now();
        assertFalse(now.isBefore(before));
    }

    @Test
    void serializable() throws Exception {
        Object[] values = {EmtInstant.parse("2026@346.53412"), EmtTime.parse("534.12emt"), EmtInstant.of(Instant.MIN)};
        for (Object v : values) {
            ByteArrayOutputStream bytes = new ByteArrayOutputStream();
            try (ObjectOutputStream out = new ObjectOutputStream(bytes)) {
                out.writeObject(v);
            }
            try (ObjectInputStream in = new ObjectInputStream(new ByteArrayInputStream(bytes.toByteArray()))) {
                Object back = in.readObject();
                assertEquals(v, back);
                assertEquals(v.toString(), back.toString());
            }
        }
    }
}
