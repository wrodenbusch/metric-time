// Earth Metric Time core for the tray clock: a self-contained, single-file port of
// reference/emt_ref.py (SPEC.md 1.0 draft). No dependencies beyond System.Numerics.
//
// Rules enforced here: integers only (no double), FLOOR division, truncated fractions,
// strict ASCII parsing, and the year number is always called WeekYear (it is the ISO
// week-numbering year, not the Gregorian year).
//
// This file is deliberately standalone so that it can be replaced by the full .NET
// library later without touching the rest of the app.

using System;
using System.Globalization;
using System.Numerics;
using System.Text.RegularExpressions;

namespace EmtTray
{
    internal readonly struct EmtFields
    {
        public EmtFields(BigInteger weekYear, int day, long nsOfDay, int weekday, bool longYear, BigInteger mjdDay)
        {
            WeekYear = weekYear; Day = day; NsOfDay = nsOfDay; Weekday = weekday; LongYear = longYear; MjdDay = mjdDay;
        }
        public BigInteger WeekYear { get; }
        public int Day { get; }            // 0-363, or 0-370 in a long year
        public long NsOfDay { get; }
        public int Weekday { get; }        // 0 = Monday ... 6 = Sunday
        public int Week => Day / 7;        // Day is never negative, so / is floor here
        public int Quarter => Day / 91;    // 4 = the leap week
        public bool LeapWeek => Day >= 364;
        public bool LongYear { get; }
        public BigInteger MjdDay { get; }
    }

    internal static class EmtCore
    {
        public const long NsPerDay = 86_400_000_000_000L;
        public const int MjdUnixEpoch = 40_587;
        private const long UnixEpochTicks = 621_355_968_000_000_000L;
        private static readonly BigInteger NsPerDayBig = NsPerDay;

        // RegexOptions.ECMAScript is not used: explicit [0-9] already excludes non-ASCII digits,
        // and \z (unlike \Z or $) does not tolerate a trailing newline.
        private static readonly Regex StampRx = new Regex(@"\A(-?)([0-9]{4,})(@|emt)([0-9]{3})(?:\.([0-9]{1,18}))?\z", RegexOptions.CultureInvariant);
        private static readonly Regex MjdRx = new Regex(@"\A(?:mjd|MJD ?)(-?)([0-9]+)(?:\.([0-9]{1,18}))?\z", RegexOptions.CultureInvariant);
        private static readonly Regex TimeRx = new Regex(@"\A([0-9]{3})(?:\.([0-9]{1,15}))?(?:emt| EMT)\z", RegexOptions.CultureInvariant);

        // ---------- floor arithmetic (C# / and % truncate toward zero) ----------

        public static BigInteger FloorDiv(BigInteger a, BigInteger b)
        {
            BigInteger q = BigInteger.DivRem(a, b, out BigInteger r);
            if (!r.IsZero && (r.Sign != b.Sign)) q -= 1;
            return q;
        }

        public static BigInteger FloorMod(BigInteger a, BigInteger b)
        {
            BigInteger r = BigInteger.Remainder(a, b);
            if (!r.IsZero && (r.Sign != b.Sign)) r += b;
            return r;
        }

        private static BigInteger Pow10(int p) => BigInteger.Pow(10, p);
        private static string Dec(BigInteger n) => n.ToString(CultureInfo.InvariantCulture);
        private static BigInteger Digits(string s) => BigInteger.Parse(s, NumberStyles.None, CultureInfo.InvariantCulture);

        // ---------- calendar ----------

        public static BigInteger DaysFromCivil(BigInteger y, int m, int d)
        {
            if (m <= 2) y -= 1;
            BigInteger era = FloorDiv(y, 400);
            BigInteger yoe = y - era * 400;
            int doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1;
            BigInteger doe = yoe * 365 + FloorDiv(yoe, 4) - FloorDiv(yoe, 100) + doy;
            return era * 146097 + doe - 719468;
        }

        public static BigInteger CivilYear(BigInteger unixDay)
        {
            BigInteger z = unixDay + 719468;
            BigInteger era = FloorDiv(z, 146097);
            BigInteger doe = z - era * 146097;
            BigInteger yoe = FloorDiv(doe - FloorDiv(doe, 1460) + FloorDiv(doe, 36524) - FloorDiv(doe, 146096), 365);
            BigInteger doy = doe - (yoe * 365 + FloorDiv(yoe, 4) - FloorDiv(yoe, 100));
            BigInteger mp = FloorDiv(doy * 5 + 2, 153);
            return yoe + era * 400 + (mp >= 10 ? 1 : 0);
        }

        public static int WeekdayOfUnixDay(BigInteger unixDay) => (int)FloorMod(unixDay + 3, 7);

        /// <summary>Unix day of day 0 of a week-year: the Monday of the week containing 4 January.</summary>
        public static BigInteger WeekYearStart(BigInteger weekYear)
        {
            BigInteger jan4 = DaysFromCivil(weekYear, 1, 4);
            return jan4 - WeekdayOfUnixDay(jan4);
        }

        public static int WeekYearLength(BigInteger weekYear) => (int)(WeekYearStart(weekYear + 1) - WeekYearStart(weekYear));

        public static bool IsLongWeekYear(BigInteger weekYear) => WeekYearLength(weekYear) == 371;

        public static EmtFields FromUnixNs(BigInteger ns)
        {
            BigInteger unixDay = FloorDiv(ns, NsPerDayBig);
            long nsOfDay = (long)(ns - unixDay * NsPerDayBig);
            int wd = WeekdayOfUnixDay(unixDay);
            BigInteger weekYear = CivilYear(unixDay - wd + 3);
            int day = (int)(unixDay - WeekYearStart(weekYear));
            return new EmtFields(weekYear, day, nsOfDay, wd, IsLongWeekYear(weekYear), unixDay + MjdUnixEpoch);
        }

        public static BigInteger ToUnixNs(BigInteger weekYear, BigInteger day, BigInteger nsOfDay)
        {
            if (day < 0 || day >= WeekYearLength(weekYear)) throw new FormatException("day out of range for year");
            if (nsOfDay < 0 || nsOfDay >= NsPerDayBig) throw new FormatException("time of day out of range");
            return (WeekYearStart(weekYear) + day) * NsPerDayBig + nsOfDay;
        }

        /// <summary>Same day number n week-years on; a leap-week day landing in a short year clamps to 363
        /// (or throws when <paramref name="clamp"/> is false).</summary>
        public static (BigInteger WeekYear, int Day, bool Clamped) PlusWeekYears(BigInteger weekYear, int day, BigInteger n, bool clamp = true)
        {
            BigInteger y = weekYear + n;
            if (day >= WeekYearLength(y))
            {
                if (!clamp) throw new ArgumentOutOfRangeException(nameof(n), "no such day in target year");
                return (y, 363, true);
            }
            return (y, day, false);
        }

        // ---------- formatting (fractions are truncated, never rounded) ----------

        private static string FracDigits(long nsOfDay, int precision)
        {
            if (precision <= 0) return "";
            return Dec(new BigInteger(nsOfDay) * Pow10(precision) / NsPerDayBig).PadLeft(precision, '0');
        }

        private static string FmtWeekYear(BigInteger y) => (y.Sign < 0 ? "-" : "") + Dec(BigInteger.Abs(y)).PadLeft(4, '0');

        private static void CheckPrecision(int precision, int min)
        {
            if (precision < min || precision > 18) throw new ArgumentOutOfRangeException(nameof(precision));
        }

        private static string Stamp(BigInteger ns, int precision, string sep)
        {
            CheckPrecision(precision, 0);
            EmtFields f = FromUnixNs(ns);
            string s = FmtWeekYear(f.WeekYear) + sep + f.Day.ToString("000", CultureInfo.InvariantCulture);
            return precision > 0 ? s + "." + FracDigits(f.NsOfDay, precision) : s;
        }

        /// <summary>"2026@346.53412"; precision 0 gives the date alone, "2026@346".</summary>
        public static string FormatStamp(BigInteger ns, int precision = 5) => Stamp(ns, precision, "@");
        /// <summary>"2026emt346.53412": the one fallback where '@' is forbidden.</summary>
        public static string FormatRestricted(BigInteger ns, int precision = 5) => Stamp(ns, precision, "emt");
        /// <summary>"2026%40346.53412": for a URL path or query.</summary>
        public static string FormatUrl(BigInteger ns, int precision = 5) => Stamp(ns, precision, "%40");

        /// <summary>"@346.534": DISPLAY ONLY. Never stored, never parsed.</summary>
        public static string FormatShort(BigInteger ns, int precision = 3)
        {
            CheckPrecision(precision, 0);
            EmtFields f = FromUnixNs(ns);
            string s = "@" + f.Day.ToString("000", CultureInfo.InvariantCulture);
            return precision > 0 ? s + "." + FracDigits(f.NsOfDay, precision) : s;
        }

        /// <summary>"534emt" or "534.12emt". Precision at least 3.</summary>
        public static string FormatTime(BigInteger ns, int precision = 3)
        {
            CheckPrecision(precision, 3);
            string d = FracDigits((long)FloorMod(ns, NsPerDayBig), precision);
            return d.Substring(0, 3) + (precision > 3 ? "." + d.Substring(3) : "") + "emt";
        }

        /// <summary>".534": clock faces only.</summary>
        public static string FormatClock(BigInteger ns, int precision = 3)
        {
            CheckPrecision(precision, 1);
            return "." + FracDigits((long)FloorMod(ns, NsPerDayBig), precision);
        }

        /// <summary>"mjd61384.53412": the Modified Julian Date, truncated toward minus infinity.</summary>
        public static string FormatMjd(BigInteger ns, int precision = 5)
        {
            CheckPrecision(precision, 0);
            BigInteger scale = Pow10(precision);
            BigInteger units = FloorDiv((ns + MjdUnixEpoch * NsPerDayBig) * scale, NsPerDayBig);
            string sign = units.Sign < 0 ? "-" : "";
            units = BigInteger.Abs(units);
            BigInteger whole = BigInteger.DivRem(units, scale, out BigInteger frac);
            return "mjd" + sign + Dec(whole) + (precision > 0 ? "." + Dec(frac).PadLeft(precision, '0') : "");
        }

        /// <summary>Unit is "d", "md" or "ud". Truncated toward zero.</summary>
        public static string FormatDuration(BigInteger ns, string unit = "d", int precision = 3)
        {
            CheckPrecision(precision, 0);
            int mult = unit switch { "d" => 1, "md" => 1000, "ud" => 1_000_000, "µd" => 1_000_000, _ => throw new ArgumentException("unit must be d, md or ud", nameof(unit)) };
            BigInteger p10 = Pow10(precision);
            BigInteger units = BigInteger.Abs(ns) * mult * p10 / NsPerDayBig;
            BigInteger whole = BigInteger.DivRem(units, p10, out BigInteger frac);
            string sign = ns.Sign < 0 && !units.IsZero ? "-" : "";
            return sign + Dec(whole) + (precision > 0 ? "." + Dec(frac).PadLeft(precision, '0') : "") + (unit == "µd" ? "ud" : unit);
        }

        // ---------- parsing (strict) ----------

        private static BigInteger FracToNs(string digits) =>
            digits.Length == 0 ? BigInteger.Zero : Digits(digits) * NsPerDayBig / Pow10(digits.Length);

        /// <summary>Stamp, restricted form or MJD day count -> unix ns of the START of the named interval.
        /// Throws FormatException on anything else.</summary>
        public static BigInteger Parse(string s)
        {
            if (s == null) throw new FormatException("not an Earth Metric Time string");
            Match m = StampRx.Match(s);
            if (m.Success)
            {
                string y = m.Groups[2].Value;
                bool neg = m.Groups[1].Length > 0;
                BigInteger yv = Digits(y);
                if ((y.Length > 4 && y[0] == '0') || (neg && yv.IsZero)) throw new FormatException("non-canonical year");
                return ToUnixNs(neg ? -yv : yv, Digits(m.Groups[4].Value), FracToNs(m.Groups[5].Value));
            }
            m = MjdRx.Match(s);
            if (m.Success)
            {
                string n = m.Groups[2].Value, f = m.Groups[3].Value;
                if (n.Length > 1 && n[0] == '0') throw new FormatException("non-canonical day count");
                BigInteger units = Digits(n + f);
                if (m.Groups[1].Length > 0)
                {
                    if (units.IsZero) throw new FormatException("negative zero");
                    units = -units;
                }
                return FloorDiv(units * NsPerDayBig, Pow10(f.Length)) - MjdUnixEpoch * NsPerDayBig;
            }
            throw new FormatException("not an Earth Metric Time string: '" + s + "'");
        }

        /// <summary>As Parse, also accepting the "%40" spelling of '@'.</summary>
        public static BigInteger ParseUrl(string s)
        {
            if (s == null) throw new FormatException("not an Earth Metric Time string");
            int i = s.IndexOf("%40", StringComparison.Ordinal);
            return Parse(i < 0 ? s : s.Substring(0, i) + "@" + s.Substring(i + 3));
        }

        public static bool IsTime(string s) => s != null && TimeRx.IsMatch(s);

        /// <summary>"534emt", "534.12emt", "534 EMT" -> ns of day.</summary>
        public static long ParseTime(string s)
        {
            Match m = s == null ? Match.Empty : TimeRx.Match(s);
            if (!m.Success) throw new FormatException("not an Earth Metric Time time of day: '" + s + "'");
            return (long)FracToNs(m.Groups[1].Value + m.Groups[2].Value);
        }

        // ---------- adapters: .NET instants count 100 ns ticks ----------

        public static BigInteger ToUnixNs(DateTimeOffset t) => (new BigInteger(t.UtcTicks) - UnixEpochTicks) * 100;

        public static BigInteger ToUnixNs(DateTime t) => (new BigInteger(t.ToUniversalTime().Ticks) - UnixEpochTicks) * 100;

        /// <summary>Floors to the 100 ns tick. Throws ArgumentOutOfRangeException outside years 0001-9999.</summary>
        public static DateTimeOffset ToDateTimeOffset(BigInteger unixNs)
        {
            BigInteger ticks = FloorDiv(unixNs, 100) + UnixEpochTicks;
            if (ticks < 0 || ticks > DateTime.MaxValue.Ticks) throw new ArgumentOutOfRangeException(nameof(unixNs), "outside the range of DateTimeOffset");
            return new DateTimeOffset((long)ticks, TimeSpan.Zero);
        }

        public static BigInteger NowUnixNs() => ToUnixNs(DateTimeOffset.UtcNow);
    }
}
