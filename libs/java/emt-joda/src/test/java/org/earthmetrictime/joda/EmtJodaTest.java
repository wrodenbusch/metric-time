package org.earthmetrictime.joda;

import static org.junit.jupiter.api.Assertions.assertEquals;

import org.earthmetrictime.EmtInstant;
import com.fasterxml.jackson.databind.JsonNode;
import java.math.BigInteger;
import org.joda.time.DateTime;
import org.joda.time.DateTimeZone;
import org.joda.time.LocalDate;
import org.junit.jupiter.api.Test;

class EmtJodaTest {

    private static final BigInteger MILLION = BigInteger.valueOf(1_000_000L);

    @Test
    void everyVectorInstantThroughJoda() {
        int rows = 0;
        int oracleRows = 0;
        DateTimeZone kolkata = DateTimeZone.forID("Asia/Kolkata");
        for (JsonNode r : Vectors.root().get("instants")) {
            BigInteger ns = new BigInteger(r.get("unix_ns").asText());
            EmtInstant t = EmtInstant.ofUnixNanos(ns);
            BigInteger[] qr = ns.divideAndRemainder(MILLION);
            long ms = (qr[1].signum() < 0 ? qr[0].subtract(BigInteger.ONE) : qr[0]).longValueExact();
            String at = "unix_ns " + ns;

            assertEquals(ms, EmtJoda.toJodaInstant(t).getMillis(), at); // floored
            DateTime dt = EmtJoda.toDateTime(t);
            assertEquals(ms, dt.getMillis(), at);
            assertEquals(DateTimeZone.UTC, dt.getZone());
            EmtInstant truncated = EmtInstant.ofEpochMilli(ms);
            assertEquals(truncated, EmtJoda.toEmt(dt), at);
            assertEquals(truncated, EmtJoda.toEmt(dt.withZone(kolkata)), at); // the zone does not matter
            assertEquals(truncated, EmtJoda.toEmt(EmtJoda.toJodaInstant(t)), at);
            assertEquals(t.atStartOfDay(), EmtJoda.ofUtcDay(EmtJoda.toUtcLocalDate(t)), at);

            // Joda's ISO week fields as an independent oracle. Joda's ISOChronology switches
            // nothing at 1582, so it is proleptic Gregorian like EMT and all rows are comparable.
            LocalDate d = EmtJoda.toUtcLocalDate(t);
            assertEquals(d.getWeekyear(), t.getWeekYear(), at);
            assertEquals(d.getWeekOfWeekyear(), t.getWeek() + 1, at);
            assertEquals(d.getDayOfWeek(), t.getWeekday() + 1, at);
            oracleRows++;
            rows++;
        }
        assertEquals(6576, rows);
        assertEquals(6576, oracleRows);
    }

    @Test
    void example() {
        DateTime chicago = new DateTime(2027, 1, 1, 6, 0, DateTimeZone.forID("America/Chicago"));
        assertEquals("2026@368.500", EmtJoda.toEmt(chicago).formatStamp(3));
        assertEquals(2027, EmtJoda.toDateTime(EmtInstant.parse("2026@368.5")).getYear());
    }
}
