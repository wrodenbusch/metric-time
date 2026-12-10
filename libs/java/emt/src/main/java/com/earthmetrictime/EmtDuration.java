package com.earthmetrictime;

import static com.earthmetrictime.EmtCalendar.NS_PER_DAY;

import java.math.BigInteger;
import java.time.Duration;

/**
 * Durations in decimal days. Earth Metric Time uses {@link java.time.Duration} as its duration
 * type; this class creates and writes them in days, millidays and microdays.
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
    private static final BigInteger BIG_NANOS_PER_SECOND = BigInteger.valueOf(1_000_000_000L);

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
}
