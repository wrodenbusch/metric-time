package com.earthmetrictime;

import static com.earthmetrictime.EmtCalendar.MAX_FRACTION_DIGITS;
import static com.earthmetrictime.EmtCalendar.MJD_UNIX_EPOCH;
import static com.earthmetrictime.EmtCalendar.NS_PER_DAY;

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

    /** floor(0.digits * NS_PER_DAY); digits has at most 18 ASCII digits and may be null. */
    static long fracToNs(String digits) {
        return fracToNs(digits, false);
    }

    private static long fracToNs(String digits, boolean ceiling) {
        if (digits == null || digits.isEmpty()) {
            return 0;
        }
        int len = digits.length();
        long v = Long.parseLong(digits);
        if (len <= 11) {
            return v * 864L * POW10[11 - len]; // exact
        }
        long scale = POW10[len - 11];
        long a = v / scale;
        long b = v % scale;
        long low = b * 864L;
        long ns = a * 864L + low / scale;
        if (ceiling && low % scale != 0) {
            ns += 1;
        }
        return ns;
    }

    private static DateTimeParseException bad(String message, CharSequence text) {
        return new DateTimeParseException(message + ": " + quote(text), text, 0);
    }

    private static String quote(CharSequence text) {
        return '"' + text.toString() + '"';
    }

    /**
     * Stamp, restricted form or day count. Returns {unixDay, nsOfDay} of the start of the named
     * interval, floored to the nanosecond.
     */
    static long[] parse(CharSequence text) {
        if (text == null) {
            throw new NullPointerException("text");
        }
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
            // -(whole + 0.f) days, floored to the nanosecond: the fraction rounds away from zero.
            long c = fracToNs(f, true);
            if (whole == 0 && c == 0) {
                throw bad("negative zero", text);
            }
            long unixDay = -whole - MJD_UNIX_EPOCH;
            return c == 0 ? new long[] {unixDay, 0} : new long[] {unixDay - 1, NS_PER_DAY - c};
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
        if (text == null) {
            throw new NullPointerException("text");
        }
        Matcher m = TIME.matcher(text);
        if (!m.matches()) {
            throw bad("not an Earth Metric Time time of day", text);
        }
        String decimals = m.group(2);
        return fracToNs(decimals == null ? m.group(1) : m.group(1) + decimals);
    }
}
