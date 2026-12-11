package org.earthmetrictime.joda;

import org.earthmetrictime.EmtInstant;
import org.joda.time.DateTime;
import org.joda.time.DateTimeZone;
import org.joda.time.Instant;
import org.joda.time.LocalDate;
import org.joda.time.ReadableInstant;
import org.joda.time.chrono.ISOChronology;

/**
 * Conversions between Earth Metric Time and Joda-Time. Everything goes through the instant
 * (milliseconds since the Unix epoch); no year number is ever copied across.
 *
 * <p>Joda-Time has millisecond resolution: converting to Joda truncates (floors) to the
 * millisecond, converting from Joda is exact.
 */
public final class EmtJoda {

    private EmtJoda() {
    }

    /** The instant of any Joda instant ({@code Instant}, {@code DateTime}, ...). Exact. */
    public static EmtInstant toEmt(ReadableInstant instant) {
        return EmtInstant.ofEpochMilli(instant.getMillis());
    }

    /** The start (00:00 UTC) of a Joda calendar date read as a <em>UTC day</em>. */
    public static EmtInstant ofUtcDay(LocalDate utcDate) {
        return EmtInstant.ofEpochMilli(utcDate.toDateTimeAtStartOfDay(DateTimeZone.UTC).getMillis());
    }

    /**
     * A Joda {@code Instant}, floored to the millisecond.
     *
     * @throws ArithmeticException if beyond the range of a {@code long} of milliseconds
     */
    public static Instant toJodaInstant(EmtInstant emt) {
        return new Instant(emt.toEpochMilli());
    }

    /**
     * A Joda {@code DateTime} in UTC (ISO chronology), floored to the millisecond.
     *
     * @throws ArithmeticException if beyond the range of a {@code long} of milliseconds
     */
    public static DateTime toDateTime(EmtInstant emt) {
        return new DateTime(emt.toEpochMilli(), ISOChronology.getInstanceUTC());
    }

    /** The Gregorian (ISO chronology) calendar date of the instant's UTC day. */
    public static LocalDate toUtcLocalDate(EmtInstant emt) {
        return new LocalDate(emt.toEpochMilli(), ISOChronology.getInstanceUTC());
    }
}
