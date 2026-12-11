package org.earthmetrictime;

import static org.earthmetrictime.EmtCalendar.NS_PER_DAY;

import java.math.BigInteger;
import java.time.Duration;
import java.time.format.DateTimeParseException;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Durations in decimal days. Earth Metric Time uses {@link java.time.Duration} as its duration
 * type; this class creates, writes and parses them in days ({@code d}), decidays ({@code dd}),
 * centidays ({@code cd}), millidays ({@code md}) and microdays ({@code ud}), and in words
 * ("2 centi", "2 centidays"; SPEC 3b).
 *
 * <p>A day is exactly 86 400 s, a deciday 2 h 24 min, a centiday 14 min 24 s, a milliday 86.4 s,
 * a microday 86.4 ms. The five units are the constants {@link #DAY}, {@link #DECIDAY},
 * {@link #CENTIDAY}, {@link #MILLIDAY} and {@link #MICRODAY} (as {@code Duration}s), and
 * {@code NS_PER_*} as nanoseconds. There is no year-length unit.
 */
public final class EmtDuration {

    /** Nanoseconds in a deciday (2 h 24 min). */
    public static final long NS_PER_DECIDAY = 8_640_000_000_000L;
    /** Nanoseconds in a centiday (14 min 24 s). */
    public static final long NS_PER_CENTIDAY = 864_000_000_000L;
    /** Nanoseconds in a milliday (86.4 s). */
    public static final long NS_PER_MILLIDAY = 86_400_000_000L;
    /** Nanoseconds in a microday (86.4 ms). */
    public static final long NS_PER_MICRODAY = 86_400_000L;

    private static final BigInteger BIG_DAY = BigInteger.valueOf(NS_PER_DAY);

    /** One day, {@code d}: exactly 86 400 s. */
    public static final Duration DAY = Duration.ofNanos(NS_PER_DAY);
    /** One deciday, {@code dd}: 2 h 24 min. */
    public static final Duration DECIDAY = Duration.ofNanos(NS_PER_DECIDAY);
    /** One centiday, {@code cd}: 14 min 24 s. */
    public static final Duration CENTIDAY = Duration.ofNanos(NS_PER_CENTIDAY);
    /** One milliday, {@code md}: 86.4 s. */
    public static final Duration MILLIDAY = Duration.ofNanos(NS_PER_MILLIDAY);
    /** One microday, {@code ud} ({@code µd}): 86.4 ms. */
    public static final Duration MICRODAY = Duration.ofNanos(NS_PER_MICRODAY);

    /** The most integer digits {@link #parseNanos(CharSequence)} reads. */
    public static final int MAX_INTEGER_DIGITS = 30;
    private static final BigInteger BIG_NANOS_PER_SECOND = BigInteger.valueOf(1_000_000_000L);

    /** {@code -?DIGITS[.DIGITS](d|dd|cd|md|ud|µd)}; ASCII digits only, matched against the whole string. */
    private static final Pattern DURATION =
            Pattern.compile("(-?)([0-9]+)(?:\\.([0-9]{1,18}))?(d|dd|cd|md|ud|\u00B5d)");

    /** The unit a duration is written in. */
    public enum Unit {
        /** Days, suffix {@code d}. */
        DAYS("d", 1L, "day", "days", "day", "days"),
        /** Decidays, suffix {@code dd}. */
        DECIDAYS("dd", 10L, "deciday", "decidays", "deci", "deci"),
        /** Centidays, suffix {@code cd}. */
        CENTIDAYS("cd", 100L, "centiday", "centidays", "centi", "centi"),
        /** Millidays, suffix {@code md}. */
        MILLIDAYS("md", 1_000L, "milliday", "millidays", "milli", "milli"),
        /** Microdays, suffix {@code ud} (the ASCII spelling of {@code µd}). */
        MICRODAYS("ud", 1_000_000L, "microday", "microdays", "micro", "micro");

        private final String suffix;
        private final long perDay;
        private final String formalOne;
        private final String formalMany;
        private final String shortOne;
        private final String shortMany;

        Unit(String suffix, long perDay, String formalOne, String formalMany, String shortOne, String shortMany) {
            this.suffix = suffix;
            this.perDay = perDay;
            this.formalOne = formalOne;
            this.formalMany = formalMany;
            this.shortOne = shortOne;
            this.shortMany = shortMany;
        }

        /** The suffix written after the number. */
        public String suffix() {
            return suffix;
        }

        /** Nanoseconds in one of this unit. */
        public long nanos() {
            return NS_PER_DAY / perDay;
        }

        /** One of this unit as a {@code Duration}. */
        public Duration duration() {
            return Duration.ofNanos(nanos());
        }

        /** The unit whose suffix this is ({@code d}, {@code dd}, {@code cd}, {@code md}, {@code ud} or {@code µd}). */
        public static Unit ofSuffix(String suffix) {
            switch (suffix) {
                case "d": return DAYS;
                case "dd": return DECIDAYS;
                case "cd": return CENTIDAYS;
                case "md": return MILLIDAYS;
                case "ud":
                case "\u00B5d": return MICRODAYS;
                default: throw new IllegalArgumentException("unknown duration unit: " + suffix);
            }
        }
    }

    /** The two ways of writing a duration in words (SPEC 3b). */
    public enum WordStyle {
        /** Everyday names, no plural except day: "1 centi", "2 centi", "2 days". */
        SHORT,
        /** Formal names: "1 centiday", "2 centidays", "2 days". */
        FORMAL
    }

    private EmtDuration() {
    }

    /** A whole number of days. */
    public static Duration ofDays(long days) {
        return Duration.ofSeconds(Math.multiplyExact(days, 86_400L));
    }

    /** A whole number of decidays (2 h 24 min each). */
    public static Duration ofDecidays(long decidays) {
        return Duration.ofSeconds(Math.multiplyExact(decidays, 8_640L));
    }

    /** A whole number of centidays (14 min 24 s each). */
    public static Duration ofCentidays(long centidays) {
        return Duration.ofSeconds(Math.multiplyExact(centidays, 864L));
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
     * {@code 0.062d}, {@code 0.625dd}, {@code 6.250cd}, {@code 62.500md}, {@code 62500.000ud}.
     * Truncated toward zero, never rounded.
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
     * Parses {@code 0.0625d}, {@code 2cd}, {@code 1.5dd}, {@code 62.5md}, {@code 10ud} ({@code 10µd}), {@code -1.5d} into a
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
        long perDay = Unit.ofSuffix(unit).perDay;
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

    // ---------- durations in words (SPEC 3b) ----------

    /**
     * The largest unit of which the duration holds at least one whole ({@code d}, {@code dd},
     * {@code cd}, {@code md}), else microdays: 30 minutes is centidays.
     */
    public static Unit autoUnit(BigInteger nanos) {
        BigInteger abs = nanos.abs();
        for (Unit u : Unit.values()) {
            if (abs.compareTo(BigInteger.valueOf(u.nanos())) >= 0) {
                return u;
            }
        }
        return Unit.MICRODAYS;
    }

    /** "2 centi": the short style, the unit chosen automatically, no decimals. */
    public static String formatWords(Duration duration) {
        return formatWordsNanos(toNanos(duration), null, WordStyle.SHORT, 0);
    }

    /** As {@link #formatWords(Duration)} in the given style: "2 centi" or "2 centidays". */
    public static String formatWords(Duration duration, WordStyle style) {
        return formatWordsNanos(toNanos(duration), null, style, 0);
    }

    /**
     * A duration in words: the number exactly as {@link #format(Duration, Unit, int)} writes it
     * (truncated toward zero), a space, and the unit's name, singular only when the number is
     * exactly {@code 1} or {@code -1}: "1 centi", "2 centidays", "0.5 days", "1.0 days".
     *
     * @param unit the unit, or {@code null} for the largest unit holding at least one whole
     * @param precision decimals, 0-18
     */
    public static String formatWords(Duration duration, Unit unit, WordStyle style, int precision) {
        return formatWordsNanos(toNanos(duration), unit, style, precision);
    }

    /** As {@link #formatWords(Duration, Unit, WordStyle, int)}, for a signed count of nanoseconds. */
    public static String formatWordsNanos(BigInteger nanos, Unit unit, WordStyle style, int precision) {
        if (style == null) {
            throw new NullPointerException("style");
        }
        Unit u = unit == null ? autoUnit(nanos) : unit;
        String num = formatNanos(nanos, u, precision);
        num = num.substring(0, num.length() - u.suffix.length());
        boolean one = num.equals("1") || num.equals("-1");
        String name = style == WordStyle.SHORT ? (one ? u.shortOne : u.shortMany) : (one ? u.formalOne : u.formalMany);
        return num + " " + name;
    }

    private static final Pattern WORDS = Pattern.compile("(-?[0-9]+(?:\\.[0-9]{1,18})?) ([a-z]+)");

    /**
     * Strictly reads a duration in words, either style ("2 centi", "1 deciday", "0.5 days", "-1 day"),
     * into signed nanoseconds, by the same rule as {@link #parseNanos(CharSequence)}. Exact spacing
     * and lower case; a singular name only with the number {@code 1} or {@code -1}, a plural never
     * with it; the short names have one form.
     *
     * @throws DateTimeParseException if the text is not exactly such a duration
     */
    public static BigInteger parseWordsNanos(CharSequence text) {
        if (text == null) {
            throw new NullPointerException("text");
        }
        if (text.length() > MAX_INTEGER_DIGITS + 32) {
            throw new DateTimeParseException("duration text too long (" + text.length() + " characters)", text, 0);
        }
        Matcher m = WORDS.matcher(text);
        if (!m.matches()) {
            throw new DateTimeParseException("not an Earth Metric Time duration in words", text, 0);
        }
        String num = m.group(1);
        String word = m.group(2);
        boolean one = num.equals("1") || num.equals("-1");
        for (Unit u : Unit.values()) {
            boolean singular = word.equals(u.formalOne) || word.equals(u.shortOne);
            boolean plural = word.equals(u.formalMany) || word.equals(u.shortMany);
            if (!singular && !plural) {
                continue;
            }
            if (singular && !plural && !one) {
                throw new DateTimeParseException("singular unit name needs the number 1", text, 0);
            }
            if (plural && !singular && one) {
                throw new DateTimeParseException("plural unit name with the number 1", text, 0);
            }
            try {
                return parseNanos(num + u.suffix);
            } catch (DateTimeParseException e) {
                throw new DateTimeParseException("not an Earth Metric Time duration in words", text, 0, e);
            }
        }
        throw new DateTimeParseException("not an Earth Metric Time duration in words (unknown unit)", text, 0);
    }

    /**
     * As {@link #parseWordsNanos(CharSequence)}, as a {@link Duration}.
     *
     * @throws DateTimeParseException if the text is not a duration in words, or too large for a {@code Duration}
     */
    public static Duration parseWords(CharSequence text) {
        BigInteger[] sn = parseWordsNanos(text).divideAndRemainder(BIG_NANOS_PER_SECOND);
        if (sn[0].bitLength() > 63) {
            throw new DateTimeParseException("duration out of range", text, 0);
        }
        return Duration.ofSeconds(sn[0].longValue(), sn[1].longValue());
    }
}
