package org.earthmetrictime;

import static org.earthmetrictime.EmtCalendar.MAX_FRACTION_DIGITS;
import static org.earthmetrictime.EmtCalendar.MJD_UNIX_EPOCH;
import static org.earthmetrictime.EmtCalendar.NS_PER_DAY;

import java.time.DateTimeException;
import java.time.format.DateTimeParseException;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Formatting and strict parsing of the written forms (SPEC section 3). Integer arithmetic only;
 * fractions are truncated, never rounded. Package-private: the public API is on
 * {@link EmtInstant}, {@link EmtTime} and {@link EmtDuration}.
 */
final class EmtFormat {

    private static final long[] POW10 = new long[19];

    static {
        long p = 1;
        for (int i = 0; i < POW10.length; i++) {
            POW10[i] = p;
            p *= 10;
        }
    }

    // matches() must consume the whole input, so no anchors are needed and a trailing newline is
    // rejected. [0-9] is ASCII only in java.util.regex (no UNICODE_CHARACTER_CLASS flag).
    private static final Pattern STAMP =
            Pattern.compile("(-?)([0-9]{4,})(@|emt)([0-9]{3})(?:\\.([0-9]{1,18}))?");
    private static final Pattern MJD =
            Pattern.compile("(?:mjd|MJD ?)(-?)([0-9]+)(?:\\.([0-9]{1,18}))?");
    private static final Pattern TIME =
            Pattern.compile("([0-9]{3})(?:\\.([0-9]{1,15}))?(?:emt| EMT)");

    private EmtFormat() {
    }

    static long pow10(int n) {
        return POW10[n];
    }

    static void checkPrecision(int precision, int min) {
        if (precision < min || precision > MAX_FRACTION_DIGITS) {
            throw new IllegalArgumentException(
                    "precision must be " + min + ".." + MAX_FRACTION_DIGITS + ": " + precision);
        }
    }

    /**
     * floor(nsOfDay * 10^precision / NS_PER_DAY) without overflow. NS_PER_DAY is 864 * 10^11.
     */
    static long fracUnits(long nsOfDay, int precision) {
        if (precision <= 11) {
            return nsOfDay / (864L * POW10[11 - precision]);
        }
        long scale = POW10[precision - 11]; // at most 10^7
        long q = nsOfDay / 864L;            // below 10^11
        long r = nsOfDay % 864L;
        return q * scale + r * scale / 864L;
    }

    static void appendPadded(StringBuilder sb, long value, int width) {
        String s = Long.toString(value);
        for (int i = s.length(); i < width; i++) {
            sb.append('0');
        }
        sb.append(s);
    }

    static void appendFraction(StringBuilder sb, long nsOfDay, int precision) {
        if (precision > 0) {
            sb.append('.');
            appendPadded(sb, fracUnits(nsOfDay, precision), precision);
        }
    }

    static void appendYear(StringBuilder sb, long weekYear) {
        if (weekYear < 0) {
            sb.append('-');
        }
        appendPadded(sb, Math.abs(weekYear), 4);
    }

    static String stamp(long weekYear, int day, long nsOfDay, int precision, String separator) {
        checkPrecision(precision, 0);
        StringBuilder sb = new StringBuilder(24);
        appendYear(sb, weekYear);
        sb.append(separator);
        appendPadded(sb, day, 3);
        appendFraction(sb, nsOfDay, precision);
        return sb.toString();
    }

    static String shortStamp(int day, long nsOfDay, int precision) {
        checkPrecision(precision, 0);
        StringBuilder sb = new StringBuilder(16).append('@');
        appendPadded(sb, day, 3);
        appendFraction(sb, nsOfDay, precision);
        return sb.toString();
    }

    static String time(long nsOfDay, int precision, String suffix) {
        if (precision < 3) {
            throw new IllegalArgumentException("a time alone has at least three digits");
        }
        checkPrecision(precision, 3);
        StringBuilder sb = new StringBuilder(24);
        appendPadded(sb, fracUnits(nsOfDay, precision), precision);
        if (precision > 3) {
            sb.insert(3, '.');
        }
        return sb.append(suffix).toString();
    }

    static String clock(long nsOfDay, int precision) {
        checkPrecision(precision, 1);
        StringBuilder sb = new StringBuilder(20);
        appendFraction(sb, nsOfDay, precision);
        return sb.toString();
    }

    /** The true MJD as a real number, truncated toward minus infinity. */
    static String mjd(long mjdDay, long nsOfDay, int precision) {
        checkPrecision(precision, 0);
        long frac = fracUnits(nsOfDay, precision);
        StringBuilder sb = new StringBuilder(28).append("mjd");
        long whole = mjdDay;
        if (mjdDay < 0) {
            // value = mjdDay + frac/10^p is negative; write its magnitude.
            sb.append('-');
            if (frac == 0) {
                whole = -mjdDay;
            } else {
                whole = -mjdDay - 1;
                frac = POW10[precision] - frac;
            }
        }
        sb.append(whole);
        if (precision > 0) {
            sb.append('.');
            appendPadded(sb, frac, precision);
        }
        return sb.toString();
    }

    // ---------- parsing ----------

    private static final java.math.BigInteger BIG_NS_PER_DAY = java.math.BigInteger.valueOf(NS_PER_DAY);

    /**
     * SPEC 3 (draft 2): the earliest whole nanosecond inside the interval
     * [units, units + 1) x 10^-len day; if the interval is narrower than a nanosecond and
     * contains none, the floor of its start. {@code units} may be negative (day counts).
     * The result lies in (-NS_PER_DAY, NS_PER_DAY) for |units| &lt; 10^len, or equals -NS_PER_DAY.
     */
    static long earliest(long units, int len) {
        if (len <= 11) {
            return units * 864L * POW10[11 - len]; // the interval start is a whole nanosecond
        }
        java.math.BigInteger scale = java.math.BigInteger.TEN.pow(len);
        java.math.BigInteger start = java.math.BigInteger.valueOf(units).multiply(BIG_NS_PER_DAY);
        java.math.BigInteger[] qr = start.divideAndRemainder(scale); // truncates toward zero
        java.math.BigInteger floor = qr[1].signum() < 0 ? qr[0].subtract(java.math.BigInteger.ONE) : qr[0];
        java.math.BigInteger ceil = qr[1].signum() == 0 ? floor : floor.add(java.math.BigInteger.ONE);
        java.math.BigInteger end = start.add(BIG_NS_PER_DAY); // (units + 1) * NS_PER_DAY
        return (ceil.multiply(scale).compareTo(end) < 0 ? ceil : floor).longValueExact();
    }

    /** Fraction digits of a day (at most 18 ASCII digits, may be null) to nanoseconds of the day. */
    static long fracToNs(String digits) {
        if (digits == null || digits.isEmpty()) {
            return 0;
        }
        return earliest(Long.parseLong(digits), digits.length());
    }

    /** No valid string is longer; longer input is refused before matching (and is not quoted back). */
    static final int MAX_PARSE_LENGTH = 64;

    private static void checkLength(CharSequence text, String message) {
        if (text == null) {
            throw new NullPointerException("text");
        }
        if (text.length() > MAX_PARSE_LENGTH) {
            throw new DateTimeParseException(message + " (" + text.length() + " characters)", text, 0);
        }
    }

    private static DateTimeParseException bad(String message, CharSequence text) {
        return new DateTimeParseException(message + ": " + quote(text), text, 0);
    }

    private static String quote(CharSequence text) {
        return '"' + text.toString() + '"';
    }

    /**
     * Stamp, restricted form or day count. Returns {unixDay, nsOfDay} of the earliest nanosecond
     * inside the named interval (SPEC 3; the floor of its start if it contains none).
     */
    static long[] parse(CharSequence text) {
        checkLength(text, "not an Earth Metric Time string");
        Matcher m = STAMP.matcher(text);
        if (m.matches()) {
            String y = m.group(2);
            boolean negative = !m.group(1).isEmpty();
            if (y.length() > 4 && y.charAt(0) == '0') {
                throw bad("non-canonical year", text);
            }
            if (y.length() > 10) {
                throw bad("year out of range", text);
            }
            long year = Long.parseLong(y);
            if (negative && year == 0) {
                throw bad("non-canonical year", text);
            }
            if (negative) {
                year = -year;
            }
            int day = Integer.parseInt(m.group(4));
            int length;
            long start;
            try {
                start = EmtCalendar.yearStart(year);
                length = EmtCalendar.yearLength(year);
            } catch (DateTimeException e) {
                throw bad("year out of range", text);
            }
            if (day >= length) {
                throw bad("day out of range for year", text);
            }
            return new long[] {start + day, fracToNs(m.group(5))};
        }
        m = MJD.matcher(text);
        if (m.matches()) {
            boolean negative = !m.group(1).isEmpty();
            String n = m.group(2);
            String f = m.group(3);
            if (n.length() > 1 && n.charAt(0) == '0') {
                throw bad("non-canonical day count", text);
            }
            if (n.length() > 12) {
                throw bad("day count out of range", text);
            }
            long whole = Long.parseLong(n);
            if (!negative) {
                return new long[] {whole - MJD_UNIX_EPOCH, fracToNs(f)};
            }
            // -(whole + 0.f) days: the earliest nanosecond in the named interval (it runs toward zero).
            long fraction = f == null || f.isEmpty() ? 0 : Long.parseLong(f);
            if (whole == 0 && fraction == 0) {
                throw bad("negative zero", text);
            }
            long e = f == null || f.isEmpty() ? 0 : earliest(-fraction, f.length()); // -NS_PER_DAY..0
            long unixDay = -whole - MJD_UNIX_EPOCH;
            return e == 0 ? new long[] {unixDay, 0} : new long[] {unixDay - 1, NS_PER_DAY + e};
        }
        throw bad("not an Earth Metric Time string", text);
    }

    /** Accepts the "%40" spelling (first occurrence only) as well as "@". */
    static long[] parseUrl(CharSequence text) {
        String s = text.toString();
        int i = s.indexOf("%40");
        return parse(i < 0 ? s : s.substring(0, i) + "@" + s.substring(i + 3));
    }

    /** "534emt", "534.12emt", "534 EMT" to nanoseconds of the day. */
    static long parseTime(CharSequence text) {
        checkLength(text, "not an Earth Metric Time time of day");
        Matcher m = TIME.matcher(text);
        if (!m.matches()) {
            throw bad("not an Earth Metric Time time of day", text);
        }
        String decimals = m.group(2);
        return fracToNs(decimals == null ? m.group(1) : m.group(1) + decimals);
    }
}
