import com.earthmetrictime.EmtCalendar;
import com.earthmetrictime.EmtDuration;
import com.earthmetrictime.EmtInstant;
import com.earthmetrictime.EmtUnit;
import com.earthmetrictime.YearOverflow;

import java.io.BufferedReader;
import java.io.BufferedWriter;
import java.io.InputStreamReader;
import java.io.OutputStreamWriter;
import java.nio.charset.StandardCharsets;

/**
 * Batch-protocol driver (see ../PROTOCOL.md) for libs/kotlin, JVM target. Written in Java against
 * the library's public Kotlin API (companion objects and `object`s are reached through
 * Companion / INSTANCE; Kotlin default arguments are passed explicitly).
 */
public final class KotlinBatch {
    static final class Unsupported extends RuntimeException {}

    public static void main(String[] args) throws Exception {
        BufferedReader in = new BufferedReader(new InputStreamReader(System.in, StandardCharsets.UTF_8));
        BufferedWriter out = new BufferedWriter(new OutputStreamWriter(System.out, StandardCharsets.UTF_8), 1 << 16);
        String line;
        while ((line = in.readLine()) != null) {
            String a;
            try {
                a = answer(line.split("\t", -1));
            } catch (Unsupported e) {
                a = "UNSUPPORTED";
            } catch (RuntimeException e) {
                a = "ERR";
            }
            out.write(a);
            out.write('\n');
        }
        out.flush();
    }

    /** Ints the library takes as Kotlin Int: a number outside Int cannot even be passed. */
    static int intArg(String s) {
        long v = Long.parseLong(s);
        if (v != (int) v) throw new Unsupported();
        return (int) v;
    }

    static long longArg(String s) {
        try {
            return Long.parseLong(s);
        } catch (NumberFormatException e) {
            throw new Unsupported();
        }
    }

    static String answer(String[] f) {
        EmtInstant.Companion I = EmtInstant.Companion;
        switch (f[0]) {
            case "format": {
                int p = Integer.parseInt(f[2]);
                EmtInstant t = I.ofUnixNanosString(f[3]);
                switch (f[1]) {
                    case "stamp": return t.formatStamp(p);
                    case "date": return t.formatDate();
                    case "restricted": return t.formatRestricted(p);
                    case "url": return t.formatUrl(p);
                    case "short": return t.formatShort(p);
                    case "time": return t.formatTime(p);
                    case "clock": return t.formatClock(p);
                    case "mjd": return t.formatMjd(p);
                    default: return "ERR";
                }
            }
            case "parse": return I.parse(f[1]).toUnixNanosString();
            case "parseurl": return I.parseUrl(f[1]).toUnixNanosString();
            case "time": return Long.toString(I.parseTimeOfDay(f[1]));
            case "fields": {
                EmtInstant t = I.ofUnixNanosString(f[1]);
                return t.getWeekYear() + " " + t.getDay() + " " + t.getNsOfDay() + " " + t.getWeekday() + " "
                        + t.getWeek() + " " + t.getQuarter() + " " + (t.isLeapWeek() ? 1 : 0) + " "
                        + (t.isLongYear() ? 1 : 0) + " " + t.getMjdDay();
            }
            case "duration": {
                EmtUnit u;
                switch (f[1]) {
                    case "d": u = EmtUnit.DAY; break;
                    case "md": u = EmtUnit.MILLIDAY; break;
                    case "ud": u = EmtUnit.MICRODAY; break;
                    default: return "ERR";
                }
                return EmtDuration.INSTANCE.format(longArg(f[3]), u, Integer.parseInt(f[2]));
            }
            case "parseduration": return Long.toString(EmtDuration.INSTANCE.parse(f[1]).toNanos());
            case "spoken": return I.spokenTime(intArg(f[1]));
            case "plusyears": {
                YearOverflow m = f[3].equals("clamp") ? YearOverflow.CLAMP
                        : f[3].equals("error") ? YearOverflow.THROW : null;
                if (m == null) return "ERR";
                return I.ofUnixNanosString(f[1]).plusYears(intArg(f[2]), m).toUnixNanosString();
            }
            case "yearinfo": {
                int y = intArg(f[1]);
                return EmtCalendar.INSTANCE.yearStart(y) + " " + EmtCalendar.INSTANCE.yearLength(y);
            }
            case "native": // EMT -> java.time.Instant -> EMT, through the JVM adapter (JavaTime.kt)
                return com.earthmetrictime.EmtJavaTime.toEmtInstant(com.earthmetrictime.EmtJavaTime.toJavaInstant(I.ofUnixNanosString(f[1]))).formatStamp(18);
            case "fromfields":
                return I.of(intArg(f[1]), intArg(f[2]), longArg(f[3])).toUnixNanosString();
            default: return "ERR";
        }
    }
}
