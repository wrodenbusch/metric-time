import com.earthmetrictime.EmtCalendar;
import com.earthmetrictime.EmtDuration;
import com.earthmetrictime.EmtInstant;
import com.earthmetrictime.EmtTime;
import com.earthmetrictime.YearOverflow;

import java.io.BufferedReader;
import java.io.BufferedWriter;
import java.io.InputStreamReader;
import java.io.OutputStreamWriter;
import java.math.BigInteger;
import java.nio.charset.StandardCharsets;

/** Batch-protocol driver (see ../PROTOCOL.md) for libs/java. Calls the public API only. */
public final class JavaBatch {
    private static final BigInteger LMIN = BigInteger.valueOf(Long.MIN_VALUE);
    private static final BigInteger LMAX = BigInteger.valueOf(Long.MAX_VALUE);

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

    static String answer(String[] f) {
        switch (f[0]) {
            case "format": {
                int p = Integer.parseInt(f[2]);
                EmtInstant t = EmtInstant.ofUnixNanos(new BigInteger(f[3]));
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
            case "parse": return EmtInstant.parse(f[1]).toUnixNanos().toString();
            case "parseurl": return EmtInstant.parseUrl(f[1]).toUnixNanos().toString();
            case "time": return Long.toString(EmtTime.parse(f[1]).getNsOfDay());
            case "fields": {
                EmtInstant t = EmtInstant.ofUnixNanos(new BigInteger(f[1]));
                return t.getWeekYear() + " " + t.getDay() + " " + t.getNsOfDay() + " " + t.getWeekday() + " "
                        + t.getWeek() + " " + t.getQuarter() + " " + (t.isLeapWeek() ? 1 : 0) + " "
                        + (t.isLongYear() ? 1 : 0) + " " + t.getMjdDay();
            }
            case "duration": {
                EmtDuration.Unit u;
                switch (f[1]) {
                    case "d": u = EmtDuration.Unit.DAYS; break;
                    case "md": u = EmtDuration.Unit.MILLIDAYS; break;
                    case "ud": u = EmtDuration.Unit.MICRODAYS; break;
                    default: return "ERR";
                }
                return EmtDuration.formatNanos(new BigInteger(f[3]), u, Integer.parseInt(f[2]));
            }
            case "parseduration": {
                BigInteger n = EmtDuration.parseNanos(f[1]);
                return n.compareTo(LMIN) < 0 || n.compareTo(LMAX) > 0 ? "ERR" : n.toString();
            }
            case "spoken": return EmtTime.spoken(Integer.parseInt(f[1]));
            case "plusyears": {
                YearOverflow m = f[3].equals("clamp") ? YearOverflow.CLAMP
                        : f[3].equals("error") ? YearOverflow.ERROR : null;
                if (m == null) return "ERR";
                return EmtInstant.ofUnixNanos(new BigInteger(f[1])).plusYears(Long.parseLong(f[2]), m)
                        .toUnixNanos().toString();
            }
            case "yearinfo": {
                long y = Long.parseLong(f[1]);
                return EmtCalendar.yearStart(y) + " " + EmtCalendar.yearLength(y);
            }
            case "native": // EMT -> java.time.Instant -> EMT, through the public adapter
                return EmtInstant.of(EmtInstant.ofUnixNanos(new BigInteger(f[1])).toInstant()).formatStamp(18);
            case "fromfields": {
                int y;
                try {
                    y = Integer.parseInt(f[1]);
                } catch (NumberFormatException e) {
                    throw new Unsupported();
                }
                return EmtInstant.of(y, Integer.parseInt(f[2]), Long.parseLong(f[3])).toUnixNanos().toString();
            }
            default: return "ERR";
        }
    }
}
