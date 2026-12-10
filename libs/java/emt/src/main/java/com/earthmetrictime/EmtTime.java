package com.earthmetrictime;

import static com.earthmetrictime.EmtCalendar.NS_PER_DAY;

import java.io.Serializable;
import java.time.DateTimeException;
import java.time.LocalTime;
import java.time.format.DateTimeParseException;

/**
 * A time alone: the part of the UTC day that has elapsed, with no date. Written {@code 534emt}
 * (millidays) or {@code 534.12emt}. Immutable; holds whole nanoseconds of the day.
 *
 * <p>A time alone is not an instant. There are no time zones: the day begins at 00:00 UTC.
 */
public final class EmtTime implements Comparable<EmtTime>, Serializable {

    private static final long serialVersionUID = 1L;

    /** The start of the day, {@code 000emt}. */
    public static final EmtTime START_OF_DAY = new EmtTime(0);

    private final long nsOfDay;

    private EmtTime(long nsOfDay) {
        this.nsOfDay = nsOfDay;
    }

    /**
     * @param nsOfDay nanoseconds since 00:00 UTC, {@code 0 <= nsOfDay < 86 400 000 000 000}
     * @throws DateTimeException if out of range
     */
    public static EmtTime ofNsOfDay(long nsOfDay) {
        if (nsOfDay < 0 || nsOfDay >= NS_PER_DAY) {
            throw new DateTimeException("time of day out of range: " + nsOfDay);
        }
        return new EmtTime(nsOfDay);
    }

    /** The UTC wall-clock time {@code time} as a fraction of the day. */
    public static EmtTime ofUtc(LocalTime time) {
        return new EmtTime(time.toNanoOfDay());
    }

    /**
     * Strictly parses {@code 534emt}, {@code 534.12emt} or the prose form {@code 534 EMT}. The
     * result is the earliest nanosecond inside the interval the text names (the floor of its
     * start if the interval contains none).
     *
     * @throws DateTimeParseException if the text is anything else
     */
    public static EmtTime parse(CharSequence text) {
        return new EmtTime(EmtFormat.parseTime(text));
    }

    /** Nanoseconds since 00:00 UTC. */
    public long getNsOfDay() {
        return nsOfDay;
    }

    /** Whole millidays elapsed, 0-999 (truncated). */
    public int getMilliday() {
        return (int) EmtFormat.fracUnits(nsOfDay, 3);
    }

    /** The same time of day on a 24-hour UTC clock. */
    public LocalTime toUtcLocalTime() {
        return LocalTime.ofNanoOfDay(nsOfDay);
    }

    /** {@code 534emt}: three digits, truncated. */
    public String format() {
        return format(3);
    }

    /**
     * {@code 534emt} (precision 3) or {@code 534.12emt} (precision 5): millidays, then decimals
     * of a milliday. Truncated.
     *
     * @param precision total digits, 3-18
     */
    public String format(int precision) {
        return EmtFormat.time(nsOfDay, precision, "emt");
    }

    /** The prose form {@code 534 EMT} or {@code 534.12 EMT}. */
    public String formatProse(int precision) {
        return EmtFormat.time(nsOfDay, precision, " EMT");
    }

    /**
     * {@code .534}: for clock faces only, never stored or exchanged.
     *
     * @param precision digits, 1-18
     */
    public String formatClock(int precision) {
        return EmtFormat.clock(nsOfDay, precision);
    }

    @Override
    public int compareTo(EmtTime other) {
        return Long.compare(nsOfDay, other.nsOfDay);
    }

    @Override
    public boolean equals(Object o) {
        return o instanceof EmtTime && ((EmtTime) o).nsOfDay == nsOfDay;
    }

    @Override
    public int hashCode() {
        return Long.hashCode(nsOfDay);
    }

    /** {@code 534.12emt}: five digits, truncated. Use {@link #getNsOfDay()} for the exact value. */
    @Override
    public String toString() {
        return format(5);
    }

    private Object readResolve() {
        return ofNsOfDay(nsOfDay);
    }
}
