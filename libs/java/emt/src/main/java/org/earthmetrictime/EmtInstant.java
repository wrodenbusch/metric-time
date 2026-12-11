package org.earthmetrictime;

import static org.earthmetrictime.EmtCalendar.MJD_UNIX_EPOCH;
import static org.earthmetrictime.EmtCalendar.NS_PER_DAY;

import java.io.Serializable;
import java.math.BigInteger;
import java.time.Clock;
import java.time.DateTimeException;
import java.time.DayOfWeek;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.time.ZonedDateTime;
import java.time.format.DateTimeParseException;
import java.time.temporal.ChronoField;
import java.time.temporal.ChronoUnit;
import java.time.temporal.TemporalAccessor;
import java.time.temporal.TemporalField;
import java.time.temporal.TemporalQueries;
import java.time.temporal.TemporalQuery;
import java.time.temporal.UnsupportedTemporalTypeException;
import java.util.Date;
import java.util.OptionalInt;

/**
 * An instant written in Earth Metric Time: a week-year, a day number counted from 0, and the
 * fraction of the UTC day elapsed, as in {@code 2026@346.534}.
 *
 * <p>Immutable and thread-safe. It wraps a {@link java.time.Instant} exactly (nanosecond
 * precision, the same range), so conversion to and from {@code java.time} loses nothing. There
 * are no time zones: the day begins at 00:00 UTC everywhere.
 *
 * <p><strong>The year is the ISO 8601 week-numbering year, not the Gregorian year.</strong> It
 * differs on a few days around most New Years (1 January 2027 is {@code 2026@368}). That is why
 * there is {@link #getWeekYear()} and deliberately no {@code getYear()}. Convert to other
 * calendars through the instant ({@link #toInstant()}), never by copying the year number.
 *
 * <p>The day number counts from 0 (it measures days elapsed). The arithmetic fields
 * {@link #getWeek()}, {@link #getWeekday()} and {@link #getQuarter()} count from 0 too (weekday 0 is
 * Monday); for display use the 1-based labels {@link #getIsoWeek()}, {@link #getIsoWeekday()},
 * {@link #getQuarterNumber()} and {@link #getWeekOfQuarter()}, or {@link #toWords(EmtWords.Style)}:
 * "Thursday · week 50 · Q4".
 *
 * <p>As a {@link TemporalAccessor} it answers for the instant and for UTC
 * ({@code INSTANT_SECONDS}, {@code NANO_OF_SECOND}, {@code EPOCH_DAY}, {@code NANO_OF_DAY},
 * {@code OFFSET_SECONDS} = 0, and the ISO {@code DAY_OF_WEEK} 1-7), which is enough for
 * {@code Instant.from}, {@code OffsetDateTime.from}, {@code ZonedDateTime.from},
 * {@code DateTimeFormatter.ISO_INSTANT} and {@code IsoFields.WEEK_BASED_YEAR}. It does not
 * answer {@code ChronoField.YEAR} or any month field.
 */
public final class EmtInstant implements Comparable<EmtInstant>, TemporalAccessor, Serializable {

    private static final long serialVersionUID = 1L;

    private static final BigInteger BIG_DAY = BigInteger.valueOf(NS_PER_DAY);
    private static final BigInteger BIG_NANOS_PER_SECOND = BigInteger.valueOf(1_000_000_000L);
    private static final long SECONDS_PER_DAY = 86_400L;

    /** 1970-01-01T00:00:00Z, which is {@code 1970@003.00000}. */
    public static final EmtInstant UNIX_EPOCH = new EmtInstant(Instant.EPOCH);

    private final Instant instant;
    private final transient long unixDay;
    private final transient long nsOfDay;
    private final transient int weekYear;
    private final transient int day;

    private EmtInstant(Instant instant) {
        this.instant = instant;
        long seconds = instant.getEpochSecond();
        this.unixDay = Math.floorDiv(seconds, SECONDS_PER_DAY);
        this.nsOfDay = Math.floorMod(seconds, SECONDS_PER_DAY) * 1_000_000_000L + instant.getNano();
        long wy = EmtCalendar.weekYearOfUnixDay(unixDay);
        this.weekYear = (int) wy;
        this.day = (int) (unixDay - EmtCalendar.yearStart(wy));
    }

    static EmtInstant ofUnixDay(long unixDay, long nsOfDay) {
        try {
            return new EmtInstant(Instant.ofEpochSecond(
                    Math.multiplyExact(unixDay, SECONDS_PER_DAY), nsOfDay));
        } catch (ArithmeticException e) {
            throw new DateTimeException("instant out of range", e);
        }
    }

    // ---------- creation ----------

    /** The current instant, from the system clock (read only). */
    public static EmtInstant now() {
        return new EmtInstant(Instant.now());
    }

    /** The current instant of a clock. The clock's zone is irrelevant. */
    public static EmtInstant now(Clock clock) {
        return new EmtInstant(clock.instant());
    }

    /** The same instant as a {@link java.time.Instant}. Exact. */
    public static EmtInstant of(Instant instant) {
        if (instant == null) {
            throw new NullPointerException("instant");
        }
        return new EmtInstant(instant);
    }

    /** The instant of an offset date-time. The offset is used to find the instant, then dropped. */
    public static EmtInstant of(OffsetDateTime dateTime) {
        return new EmtInstant(dateTime.toInstant());
    }

    /** The instant of a zoned date-time. The zone is used to find the instant, then dropped. */
    public static EmtInstant of(ZonedDateTime dateTime) {
        return new EmtInstant(dateTime.toInstant());
    }

    /**
     * The start (00:00 UTC) of a Gregorian calendar date read as a <em>UTC day</em>. A
     * {@link LocalDate} has no zone; this method states the assumption in its name.
     */
    public static EmtInstant ofUtcDay(LocalDate utcDate) {
        return ofUnixDay(utcDate.toEpochDay(), 0);
    }

    /**
     * The instant of a legacy {@link java.util.Date} (millisecond precision). A
     * {@code java.sql.Timestamp} keeps its nanoseconds; {@code java.sql.Date} and
     * {@code java.sql.Time} are read by their millisecond value.
     */
    public static EmtInstant of(Date date) {
        Instant i;
        try {
            i = date.toInstant();
        } catch (UnsupportedOperationException e) { // java.sql.Date and java.sql.Time
            i = Instant.ofEpochMilli(date.getTime());
        }
        return new EmtInstant(i);
    }

    /** From milliseconds since the Unix epoch. */
    public static EmtInstant ofEpochMilli(long epochMilli) {
        return new EmtInstant(Instant.ofEpochMilli(epochMilli));
    }

    /** From seconds since the Unix epoch plus a nanosecond adjustment. */
    public static EmtInstant ofEpochSecond(long epochSecond, long nanoAdjustment) {
        return new EmtInstant(Instant.ofEpochSecond(epochSecond, nanoAdjustment));
    }

    /** From nanoseconds since the Unix epoch (covers roughly 1677 to 2262). */
    public static EmtInstant ofUnixNanos(long unixNanos) {
        return new EmtInstant(Instant.ofEpochSecond(
                Math.floorDiv(unixNanos, 1_000_000_000L), Math.floorMod(unixNanos, 1_000_000_000L)));
    }

    /**
     * From nanoseconds since the Unix epoch, of any size.
     *
     * @throws DateTimeException if beyond the range of {@link java.time.Instant}
     */
    public static EmtInstant ofUnixNanos(BigInteger unixNanos) {
        BigInteger[] qr = unixNanos.divideAndRemainder(BIG_NANOS_PER_SECOND);
        BigInteger q = qr[0];
        long r = qr[1].longValue();
        if (r < 0) { // BigInteger division truncates toward zero; make it a floor division
            q = q.subtract(BigInteger.ONE);
            r += 1_000_000_000L;
        }
        if (q.bitLength() > 63) {
            throw new DateTimeException("instant out of range");
        }
        return new EmtInstant(Instant.ofEpochSecond(q.longValue(), r));
    }

    /**
     * The start of a day.
     *
     * @param weekYear the week-year (ISO 8601 week-numbering year)
     * @param day day of the week-year counted from 0: 0-363, or 0-370 in a long year
     * @throws DateTimeException if the day does not exist in that week-year
     */
    public static EmtInstant of(int weekYear, int day) {
        return of(weekYear, day, 0L);
    }

    /**
     * @param weekYear the week-year (ISO 8601 week-numbering year)
     * @param day day of the week-year counted from 0: 0-363, or 0-370 in a long year
     * @param nsOfDay nanoseconds since 00:00 UTC
     * @throws DateTimeException if the day does not exist in that week-year, or the time of day
     *     is out of range
     */
    public static EmtInstant of(int weekYear, int day, long nsOfDay) {
        if (day < 0 || day >= EmtCalendar.yearLength(weekYear)) {
            throw new DateTimeException("day out of range for year: " + weekYear + " day " + day);
        }
        if (nsOfDay < 0 || nsOfDay >= NS_PER_DAY) {
            throw new DateTimeException("time of day out of range: " + nsOfDay);
        }
        return ofUnixDay(EmtCalendar.yearStart(weekYear) + day, nsOfDay);
    }

    /** A day and a time alone. */
    public static EmtInstant of(int weekYear, int day, EmtTime time) {
        return of(weekYear, day, time.getNsOfDay());
    }

    /** The start of a Modified Julian Day. */
    public static EmtInstant ofMjdDay(long mjdDay) {
        return ofUnixDay(Math.subtractExact(mjdDay, MJD_UNIX_EPOCH), 0);
    }

    /**
     * The instant of any temporal object that has one ({@code Instant}, {@code OffsetDateTime},
     * {@code ZonedDateTime}, ...). Usable as a {@link TemporalQuery}:
     * {@code zonedDateTime.query(EmtInstant::from)}.
     *
     * @throws DateTimeException if the object has no instant (a {@code LocalDate} or
     *     {@code LocalDateTime} does not: see {@link #ofUtcDay(LocalDate)})
     */
    public static EmtInstant from(TemporalAccessor temporal) {
        if (temporal instanceof EmtInstant) {
            return (EmtInstant) temporal;
        }
        return new EmtInstant(Instant.from(temporal));
    }

    /**
     * Strictly parses a stamp ({@code 2026@346.534}), a date ({@code 2026@346}), the restricted
     * form ({@code 2026emt346.534}) or a day count ({@code mjd61384.534}, {@code MJD 61384.534}).
     * The whole text must match. The result is the <em>earliest nanosecond inside</em> the
     * interval the text names (the floor of its start if the interval contains none), so
     * {@code parse(t.formatStamp(p))} equals {@code t} exactly for {@code p >= 14} and
     * {@code parse(s).formatStamp(p)} gives {@code s} back.
     *
     * @throws DateTimeParseException if the text is not one of those forms, or names a day that
     *     does not exist ({@code 2025@364})
     */
    public static EmtInstant parse(CharSequence text) {
        return fromParsed(EmtFormat.parse(text), text);
    }

    /** As {@link #parse}, also accepting the URL spelling {@code 2026%40346.534}. */
    public static EmtInstant parseUrl(CharSequence text) {
        return fromParsed(EmtFormat.parseUrl(text), text);
    }

    private static EmtInstant fromParsed(long[] dayAndNs, CharSequence text) {
        try {
            return ofUnixDay(dayAndNs[0], dayAndNs[1]);
        } catch (DateTimeException e) {
            throw new DateTimeParseException("instant out of range: \"" + text + '"', text, 0, e);
        }
    }

    // ---------- fields ----------

    /**
     * The week-year: the ISO 8601 week-numbering year. <strong>Not the Gregorian year.</strong>
     */
    public int getWeekYear() {
        return weekYear;
    }

    /** Day of the week-year, counted from 0: 0-363, or 0-370 in a long year. */
    public int getDay() {
        return day;
    }

    /** Spoken English form of the time of day, truncated to the milliday: "five thirty-four E M T". */
    public String toSpoken() {
        return EmtTime.spoken((int) (nsOfDay / 86_400_000_000L));
    }

    /** Nanoseconds since the start of the UTC day. */
    public long getNsOfDay() {
        return nsOfDay;
    }

    /** The time alone. */
    public EmtTime getTime() {
        return EmtTime.ofNsOfDay(nsOfDay);
    }

    /** Whole millidays elapsed today, 0-999 (truncated). */
    public int getMilliday() {
        return (int) EmtFormat.fracUnits(nsOfDay, 3);
    }

    /** Weekday counted from 0: 0 = Monday ... 6 = Sunday. For display use {@link #getIsoWeekday()}. */
    public int getWeekday() {
        return day % 7;
    }

    /** Week of the week-year counted from 0: 0-51, or 0-52 in a long year. For display use {@link #getIsoWeek()}. */
    public int getWeek() {
        return day / 7;
    }

    /**
     * Quarter counted from 0: 0-3. The value 4 means the leap week (days 364-370), which belongs
     * to no quarter. For display use {@link #getQuarterNumber()} (Q1-Q4).
     */
    public int getQuarter() {
        return day / 91;
    }

    /** Whether this day is in the leap week (days 364-370 of a long year). */
    public boolean isLeapWeek() {
        return day >= 364;
    }

    // ---------- display labels (SPEC 3a: weeks, weekdays and quarters are labelled from 1) ----------

    /** ISO 8601 week number, 1-52, or 53 in a long year: {@link #getWeek()} plus 1. */
    public int getIsoWeek() {
        return day / 7 + 1;
    }

    /** ISO weekday: 1 = Monday ... 7 = Sunday ({@link #getWeekday()} plus 1). */
    public int getIsoWeekday() {
        return day % 7 + 1;
    }

    /** The weekday as a {@link DayOfWeek}. */
    public DayOfWeek getDayOfWeek() {
        return DayOfWeek.of(day % 7 + 1);
    }

    /** English weekday name, "Monday" ... "Sunday". */
    public String getWeekdayName() {
        return EmtWords.weekdayName(day % 7 + 1);
    }

    /** Quarter label, 1-4; empty in the leap week, which belongs to no quarter. */
    public OptionalInt getQuarterNumber() {
        return day >= 364 ? OptionalInt.empty() : OptionalInt.of(day / 91 + 1);
    }

    /**
     * Moon, 1-13: the optional four-week division of the week-year (SPEC 3a). Empty in the leap
     * week, which belongs to no moon.
     */
    public OptionalInt getMoon() {
        return day >= 364 ? OptionalInt.empty() : OptionalInt.of(day / 28 + 1);
    }

    /** Day of the moon, 1-28 (every moon begins on a Monday); empty in the leap week. */
    public OptionalInt getDayOfMoon() {
        return day >= 364 ? OptionalInt.empty() : OptionalInt.of(day % 28 + 1);
    }

    /** Week of the quarter, 1-13; empty in the leap week. */
    public OptionalInt getWeekOfQuarter() {
        return day >= 364 ? OptionalInt.empty() : OptionalInt.of(day % 91 / 7 + 1);
    }

    /**
     * This day in words, in the given style (SPEC 3a): {@code toWords(EmtWords.Style.QUARTER)} is
     * "the 11th Thursday of Q4 2026" and {@code toWords(EmtWords.Style.DISPLAY)} is
     * "Thursday · week 50 · Q4". The time of day is not written.
     */
    public String toWords(EmtWords.Style style) {
        return EmtWords.format(weekYear, day, style);
    }

    /** This day as the nth weekday of its quarter: "the 11th Thursday of Q4 2026" (or "leap Thursday 2026"). */
    public String toWords() {
        return toWords(EmtWords.Style.QUARTER);
    }

    /**
     * Strictly reads a date in words ("2026 day 346", "the 11th Thursday of Q4 2026", "the 11th
     * Thursday of Fall 2026", "the 50th Thursday of 2026", "Thursday of week 50, 2026", "leap
     * Thursday 2026") and returns the start of that day. See {@link EmtWords#parse}.
     *
     * @throws DateTimeParseException if the text is not exactly one of those forms
     */
    public static EmtInstant parseWords(CharSequence text) {
        return EmtWords.parse(text);
    }

    /**
     * The start (00:00 UTC) of the next nth given weekday of a quarter strictly after this instant:
     * {@code t.nextQuarterly(3, DayOfWeek.MONDAY)} is the next "third Monday of the quarter".
     *
     * @param n 1-13, or -1 to -13 counting from the end of the quarter
     * @throws DateTimeException if an argument is out of range
     */
    public EmtInstant nextQuarterly(int n, DayOfWeek weekday) {
        return nextQuarterly(n, weekday.getValue());
    }

    /** As {@link #nextQuarterly(int, DayOfWeek)}, with an ISO weekday (1 = Monday ... 7 = Sunday). */
    public EmtInstant nextQuarterly(int n, int isoWeekday) {
        for (int y = weekYear; y <= weekYear + 1; y++) {
            for (int q = 1; q <= 4; q++) {
                EmtInstant t = of(y, EmtCalendar.nthWeekdayOfQuarter(y, q, n, isoWeekday));
                if (t.isAfter(this)) {
                    return t;
                }
            }
        }
        throw new AssertionError("unreachable");
    }

    /** Whether this week-year has 371 days. */
    public boolean isLongYear() {
        return EmtCalendar.isLongYear(weekYear);
    }

    /** Number of days in this week-year: 364 or 371. */
    public int getYearLength() {
        return EmtCalendar.yearLength(weekYear);
    }

    /** The Modified Julian Day number of this day ({@code unix day + 40587}). */
    public long getMjdDay() {
        return unixDay + MJD_UNIX_EPOCH;
    }

    /** Whole days since 1970-01-01 (floor). */
    public long getUnixDay() {
        return unixDay;
    }

    // ---------- conversion ----------

    /** The same instant. Exact. */
    public Instant toInstant() {
        return instant;
    }

    /** The same instant at offset UTC. */
    public OffsetDateTime toOffsetDateTime() {
        return instant.atOffset(ZoneOffset.UTC);
    }

    /** The same instant in zone UTC. */
    public ZonedDateTime toZonedDateTime() {
        return instant.atZone(ZoneOffset.UTC);
    }

    /** The Gregorian calendar date of this day in UTC. */
    public LocalDate toUtcLocalDate() {
        return LocalDate.ofEpochDay(unixDay);
    }

    /**
     * A legacy {@link java.util.Date}, truncated (floored) to the millisecond.
     *
     * @throws ArithmeticException if beyond the range of a {@code long} of milliseconds
     */
    public Date toDate() {
        return new Date(instant.toEpochMilli());
    }

    /**
     * Milliseconds since the Unix epoch, truncated (floored).
     *
     * @throws ArithmeticException on overflow
     */
    public long toEpochMilli() {
        return instant.toEpochMilli();
    }

    /** Whole seconds since the Unix epoch (floor). */
    public long getEpochSecond() {
        return instant.getEpochSecond();
    }

    /** Nanoseconds since the Unix epoch. Exact, of any size. */
    public BigInteger toUnixNanos() {
        return BigInteger.valueOf(unixDay).multiply(BIG_DAY).add(BigInteger.valueOf(nsOfDay));
    }

    /**
     * Nanoseconds since the Unix epoch as a {@code long}.
     *
     * @throws ArithmeticException outside roughly 1677 to 2262
     */
    public long toUnixNanosExact() {
        return Math.addExact(Math.multiplyExact(instant.getEpochSecond(), 1_000_000_000L), instant.getNano());
    }

    // ---------- arithmetic ----------

    /** This instant plus a duration. */
    public EmtInstant plus(Duration duration) {
        return new EmtInstant(instant.plus(duration));
    }

    /** This instant minus a duration. */
    public EmtInstant minus(Duration duration) {
        return new EmtInstant(instant.minus(duration));
    }

    /** Plain addition on the instant: {@code days} times 86 400 s. */
    public EmtInstant plusDays(long days) {
        return new EmtInstant(instant.plus(days, ChronoUnit.DAYS));
    }

    /** Plain addition on the instant: {@code weeks} times 7 days. */
    public EmtInstant plusWeeks(long weeks) {
        return plusDays(Math.multiplyExact(weeks, 7L));
    }

    /** Adds millidays (86.4 s each). */
    public EmtInstant plusMillidays(long millidays) {
        return new EmtInstant(instant.plusMillis(Math.multiplyExact(millidays, 86_400L)));
    }

    /** Adds nanoseconds. */
    public EmtInstant plusNanos(long nanos) {
        return new EmtInstant(instant.plusNanos(nanos));
    }

    /**
     * The same day number and time of day {@code years} week-years later. A leap-week day
     * (364-370) that lands in a short year clamps to day 363.
     */
    public EmtInstant plusYears(long years) {
        return plusYears(years, YearOverflow.CLAMP);
    }

    /**
     * The same day number and time of day {@code years} week-years later.
     *
     * @throws DateTimeException with {@link YearOverflow#ERROR}, if the day does not exist in the
     *     target week-year
     */
    public EmtInstant plusYears(long years, YearOverflow overflow) {
        if (overflow == null) {
            throw new NullPointerException("overflow");
        }
        long y = Math.addExact((long) weekYear, years);
        int d = day;
        if (d >= EmtCalendar.yearLength(y)) {
            if (overflow != YearOverflow.CLAMP) {
                throw new DateTimeException("no day " + d + " in week-year " + y);
            }
            d = 363;
        }
        return ofUnixDay(EmtCalendar.yearStart(y) + d, nsOfDay);
    }

    /** The start of this day (00:00 UTC). */
    public EmtInstant atStartOfDay() {
        return nsOfDay == 0 ? this : ofUnixDay(unixDay, 0);
    }

    /** This day at another time. */
    public EmtInstant with(EmtTime time) {
        return ofUnixDay(unixDay, time.getNsOfDay());
    }

    /** The duration from this instant to another (negative if the other is earlier). */
    public Duration until(EmtInstant other) {
        return Duration.between(instant, other.instant);
    }

    // ---------- written forms ----------

    /**
     * The stamp with the library default of five fraction digits, {@code 2026@346.53412}.
     * Truncated, so it names the 0.864 s interval containing the instant. A stamp of fewer than
     * 14 digits is a reading, not a lossless encoding: use {@code formatStamp(14)} (or more, up
     * to 18), {@link #toInstant()} or {@link #toUnixNanos()} when the exact instant matters.
     */
    @Override
    public String toString() {
        return formatStamp(5);
    }

    /** {@code 2026@346.53412}. */
    public String formatStamp() {
        return formatStamp(5);
    }

    /**
     * The canonical stamp, {@code 2026@346.534} at precision 3. Precision 0 gives the date alone.
     * Truncated, never rounded.
     *
     * @param precision fraction digits, 0-18
     */
    public String formatStamp(int precision) {
        return EmtFormat.stamp(weekYear, day, nsOfDay, precision, "@");
    }

    /** The date alone, {@code 2026@346}. */
    public String formatDate() {
        return formatStamp(0);
    }

    /**
     * {@code 2026emt346.534}: the only fallback for identifiers that forbid {@code @} (container
     * tags, DNS labels, ...).
     *
     * @param precision fraction digits, 0-18
     */
    public String formatRestricted(int precision) {
        return EmtFormat.stamp(weekYear, day, nsOfDay, precision, "emt");
    }

    /**
     * {@code 2026%40346.534}: for a URL path segment or query value. Never put a stamp directly
     * after {@code //}.
     *
     * @param precision fraction digits, 0-18
     */
    public String formatUrl(int precision) {
        return EmtFormat.stamp(weekYear, day, nsOfDay, precision, "%40");
    }

    /**
     * {@code @346.534}: the year is implied. Displays and running prose only; never stored,
     * exchanged or parsed.
     *
     * @param precision fraction digits, 0-18
     */
    public String formatShort(int precision) {
        return EmtFormat.shortStamp(day, nsOfDay, precision);
    }

    /** {@code 534emt}. */
    public String formatTime() {
        return formatTime(3);
    }

    /**
     * The time alone: {@code 534emt} (precision 3), {@code 534.12emt} (precision 5).
     *
     * @param precision total digits, 3-18
     */
    public String formatTime(int precision) {
        return EmtFormat.time(nsOfDay, precision, "emt");
    }

    /**
     * {@code .534}: clock faces only.
     *
     * @param precision digits, 1-18
     */
    public String formatClock(int precision) {
        return EmtFormat.clock(nsOfDay, precision);
    }

    /** {@code mjd61384.53412}. */
    public String formatMjd() {
        return formatMjd(5);
    }

    /**
     * The day count: the Modified Julian Date as a real number, truncated toward minus infinity,
     * always labelled, {@code mjd61384.534}.
     *
     * @param precision fraction digits, 0-18
     */
    public String formatMjd(int precision) {
        return EmtFormat.mjd(getMjdDay(), nsOfDay, precision);
    }

    // ---------- TemporalAccessor ----------

    @Override
    public boolean isSupported(TemporalField field) {
        if (field instanceof ChronoField) {
            switch ((ChronoField) field) {
                case INSTANT_SECONDS:
                case NANO_OF_SECOND:
                case MICRO_OF_SECOND:
                case MILLI_OF_SECOND:
                case EPOCH_DAY:
                case NANO_OF_DAY:
                case DAY_OF_WEEK:
                case OFFSET_SECONDS:
                    return true;
                default:
                    return false;
            }
        }
        return field != null && field.isSupportedBy(this);
    }

    @Override
    public long getLong(TemporalField field) {
        if (field instanceof ChronoField) {
            switch ((ChronoField) field) {
                case INSTANT_SECONDS:
                    return instant.getEpochSecond();
                case NANO_OF_SECOND:
                    return instant.getNano();
                case MICRO_OF_SECOND:
                    return instant.getNano() / 1_000;
                case MILLI_OF_SECOND:
                    return instant.getNano() / 1_000_000;
                case EPOCH_DAY:
                    return unixDay;
                case NANO_OF_DAY:
                    return nsOfDay;
                case DAY_OF_WEEK:
                    return getWeekday() + 1;
                case OFFSET_SECONDS:
                    return 0;
                default:
                    throw new UnsupportedTemporalTypeException("Unsupported field: " + field);
            }
        }
        return field.getFrom(this);
    }

    @Override
    @SuppressWarnings("unchecked")
    public <R> R query(TemporalQuery<R> query) {
        if (query == TemporalQueries.precision()) {
            return (R) ChronoUnit.NANOS;
        }
        return TemporalAccessor.super.query(query);
    }

    // ---------- value semantics ----------

    @Override
    public int compareTo(EmtInstant other) {
        return instant.compareTo(other.instant);
    }

    /** Whether this instant is strictly before another. */
    public boolean isBefore(EmtInstant other) {
        return instant.isBefore(other.instant);
    }

    /** Whether this instant is strictly after another. */
    public boolean isAfter(EmtInstant other) {
        return instant.isAfter(other.instant);
    }

    @Override
    public boolean equals(Object o) {
        return o instanceof EmtInstant && ((EmtInstant) o).instant.equals(instant);
    }

    @Override
    public int hashCode() {
        return instant.hashCode() ^ 0x454d54;
    }

    private Object readResolve() {
        return new EmtInstant(instant);
    }
}
