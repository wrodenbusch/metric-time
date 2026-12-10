package com.earthmetrictime;

import static com.earthmetrictime.EmtCalendar.NS_PER_DAY;

import java.math.BigInteger;
import java.time.Duration;
import java.time.format.DateTimeParseException;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Durations in decimal days. Earth Metric Time uses {@link java.time.Duration} as its duration
 * type; this class creates, writes and parses them in days, millidays and microdays.
 *
 * <p>A day is exactly 86 400 s, a milliday 86.4 s, a microday 86.4 ms. There is no year-length
 * unit. Deciday and centiday have no symbol and are always written as words.
 */
public final class EmtDuration {

    /** Nanoseconds in a milliday (86.4 s). */
    public static final long NS_PER_MILLIDAY = 86_400_000_000L;
    /** Nanoseconds in a microday (86.4 ms). */
    public static final long NS_PER_MICRODAY = 86_400_000L;

    private static final BigInteger BIG_DAY = BigInteger.valueOf(NS_PER_DAY);

    /** The most integer digits {@link #parseNanos(CharSequence)} reads. */
    public static final int MAX_INTEGER_DIGITS = 30;
    private static final BigInteger BIG_NANOS_PER_SECOND = BigInteger.valueOf(1_000_000_000L);

    /** {@code -?DIGITS[.DIGITS](d|md|ud|µd)}; ASCII digits only, matched against the whole string. */
    private static final Pattern DURATION =
            Pattern.compile("(-?)([0-9]+)(?:\\.([0-9]{1,18}))?(d|md|ud|\u00B5d)");

    /** The unit a duration is written in. */
    public enum Unit {
        /** Days, suffix {@code d}. */
        DAYS("d", 1L),
        /** Millidays, suffix {@code md}. */
        MILLIDAYS("md", 1_000L),
        /** Microdays, suffix {@code ud} (the ASCII spelling of {@code µd}). */
        MICRODAYS("ud", 1_000_000L);

        private final String suffix;
        private final long perDay;

        Unit(String suffix, long perDay) {
            this.suffix = suffix;
            this.perDay = perDay;
        }

        /** The suffix written after the number. */
        public String suffix() {
            return suffix;
        }
    }

    private EmtDuration() {
    }

    /** A whole number of days. */
    public static Duration ofDays(long days) {
        return Duration.ofSeconds(Math.multiplyExact(days, 86_400L));
    }

    /** A whole number of millidays (86.4 s each). */
    public static Duration ofMillidays(long millidays) {
        return Duration.ofMillis(Math.multiplyExact(millidays, 86_400L));
    }

    /** A whole number of microdays (86.4 ms each). */
    public static Duration ofMicrodays(long microdays) {
        return Duration.ofNanos(Math.multiplyExact(microdays, NS_PER_MICRODAY));
    }

    /** Exact nanoseconds of a duration. */
    public static BigInteger toNanos(Duration duration) {
        return BigInteger.valueOf(duration.getSeconds()).multiply(BIG_NANOS_PER_SECOND)
                .add(BigInteger.valueOf(duration.getNano()));
    }

    /** {@code 0.062d}: decimal days with three decimals. */
    public static String format(Duration duration) {
        return format(duration, Unit.DAYS, 3);
    }

    /**
     * {@code 0.062d}, {@code 62.5md}, {@code 62500ud}. Truncated toward zero, never rounded.
     *
     * @param precision decimals, 0-18
     */
    public static String format(Duration duration, Unit unit, int precision) {
        return formatNanos(toNanos(duration), unit, precision);
    }

    /** As {@link #format(Duration, Unit, int)}, for a signed count of nanoseconds. */
    public static String formatNanos(long nanos, Unit unit, int precision) {
        return formatNanos(BigInteger.valueOf(nanos), unit, precision);
    }

    /** As {@link #format(Duration, Unit, int)}, for a signed count of nanoseconds. */
    public static String formatNanos(BigInteger nanos, Unit unit, int precision) {
        EmtFormat.checkPrecision(precision, 0);
        BigInteger pow = BigInteger.TEN.pow(precision);
        BigInteger units = nanos.abs().multiply(BigInteger.valueOf(unit.perDay)).multiply(pow).divide(BIG_DAY);
        BigInteger[] wf = units.divideAndRemainder(pow);
        StringBuilder sb = new StringBuilder();
        if (nanos.signum() < 0 && units.signum() != 0) {
            sb.append('-');
        }
        sb.append(wf[0]);
        if (precision > 0) {
            sb.append('.');
            String f = wf[1].toString();
            for (int i = f.length(); i < precision; i++) {
                sb.append('0');
            }
            sb.append(f);
        }
        return sb.append(unit.suffix).toString();
    }

    /**
     * Parses {@code 0.0625d}, {@code 62.5md}, {@code 10ud} ({@code 10µd}), {@code -1.5d} into a
     * signed count of nanoseconds. Strict: no whitespace, no {@code +},
     * no leading zeros beyond a single {@code 0}, at most 18 fraction digits, lower-case units.
     *
     * <p>The magnitude is found by the same rule as for instants: the smallest whole number of
     * nanoseconds inside the interval the digits name, or the start of that interval truncated
     * toward zero if it holds none. So {@code format(parse(s))} gives {@code s} back, and
     * 14 or more decimals of a day (15 of a milliday, 12 of a microday) carry a nanosecond
     * duration exactly.
     * The result is exact, which is why it is a {@code BigInteger}: {@code 123456789.123456789d}
     * does not fit a {@code long}. The integer part may have at most {@value #MAX_INTEGER_DIGITS}
     * digits (about 10<sup>30</sup> days, far beyond any {@code Duration}); longer text is refused
     * before any conversion, because converting a long digit string takes time quadratic in its length.
     *
     * @throws DateTimeParseException if the text is not a duration, or its integer part is too long
     */
    public static BigInteger parseNanos(CharSequence text) {
        if (text == null) {
            throw new NullPointerException("text");
        }
        if (text.length() > MAX_INTEGER_DIGITS + 22) { // sign, point, 18 decimals, two-letter unit
            throw new DateTimeParseException("duration text too long (" + text.length() + " characters)", text, 0);
        }
        Matcher m = DURATION.matcher(text);
        if (!m.matches()) {
            throw new DateTimeParseException("not an Earth Metric Time duration", text, 0);
        }
        String whole = m.group(2);
        String frac = m.group(3) == null ? "" : m.group(3);
        if (whole.length() > 1 && whole.charAt(0) == '0') {
            throw new DateTimeParseException("non-canonical duration (leading zero)", text, 0);
        }
        if (whole.length() > MAX_INTEGER_DIGITS) {
            throw new DateTimeParseException("duration out of range (too many integer digits)", text, 0);
        }
        String unit = m.group(4);
        long perDay = unit.equals("d") ? 1L : unit.equals("md") ? 1_000L : 1_000_000L;
        // The same rule as for instants, applied to the magnitude: the smallest whole number of
        // nanoseconds inside [units, units + 1) / scale days, else the floor of its start.
        BigInteger units = new BigInteger(whole + frac);
        BigInteger scale = BigInteger.valueOf(perDay).multiply(BigInteger.TEN.pow(frac.length()));
        BigInteger start = units.multiply(BIG_DAY);
        BigInteger[] qr = start.divideAndRemainder(scale); // non-negative: the quotient is the floor
        BigInteger ns = qr[0];
        if (qr[1].signum() != 0) {
            BigInteger ceil = qr[0].add(BigInteger.ONE);
            if (ceil.multiply(scale).compareTo(start.add(BIG_DAY)) < 0) {
                ns = ceil;
            }
        }
        return m.group(1).isEmpty() ? ns : ns.negate();
    }

    /**
     * As {@link #parseNanos(CharSequence)}, as a {@link Duration}. A {@code Duration} holds about
     * ±292 billion years, far more than any instant this library can represent.
     *
     * @throws DateTimeParseException if the text is not a duration, or is too large for a {@code Duration}
     */
    public static Duration parse(CharSequence text) {
        BigInteger[] sn = parseNanos(text).divideAndRemainder(BIG_NANOS_PER_SECOND);
        if (sn[0].bitLength() > 63) {
            throw new DateTimeParseException("duration out of range", text, 0);
        }
        return Duration.ofSeconds(sn[0].longValue(), sn[1].longValue());
    }
}
