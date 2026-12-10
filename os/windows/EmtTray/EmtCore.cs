// Earth Metric Time core for the tray clock: a self-contained, single-file port of
// reference/emt_ref.py (SPEC.md 1.0 draft 6). No dependencies beyond System.Numerics.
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
        // 1-based display labels (SPEC section 3a); the leap week has no quarter (null)
        public int IsoWeek => Day / 7 + 1;              // 1-53, the ISO 8601 week number
        public int IsoWeekday => Weekday + 1;           // 1 = Monday ... 7 = Sunday
        public int? QuarterNumber => LeapWeek ? (int?)null : Day / 91 + 1;
        public int? WeekOfQuarter => LeapWeek ? (int?)null : Day % 91 / 7 + 1;
        public string WeekdayName => EmtCore.WeekdayNames[Weekday];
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

        /// <summary>The earliest whole nanosecond inside [units/scale, (units+1)/scale) days; if that
        /// interval is narrower than a nanosecond and contains none, the floor of its start
        /// (reference: _earliest). Makes Format(Parse(s), p) == s, and Parse(Format(t, p)) == t once p >= 14.</summary>
        private static BigInteger Earliest(BigInteger units, BigInteger scale)
        {
            BigInteger c = -FloorDiv(-units * NsPerDayBig, scale); // ceiling of the interval start
            return c * scale < (units + 1) * NsPerDayBig ? c : FloorDiv(units * NsPerDayBig, scale);
        }

        private static BigInteger FracToNs(string digits) =>
            digits.Length == 0 ? BigInteger.Zero : Earliest(Digits(digits), Pow10(digits.Length));

        /// <summary>Stamp, restricted form or MJD day count -> unix ns: the earliest nanosecond inside
        /// the named interval (its start, for up to 11 fraction digits). Throws FormatException on anything else.</summary>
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
                return Earliest(units, Pow10(f.Length)) - MjdUnixEpoch * NsPerDayBig;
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

        // ---------- durations and speech ----------

        private static readonly Regex DurationRx = new Regex(@"\A(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|md|ud|\u00B5d)\z", RegexOptions.CultureInvariant);

        /// <summary>"0.0625d", "62.5md", "10ud", "-1.5d" -> signed nanoseconds: the earliest rule applied
        /// to the magnitude, then the sign. Strict; throws FormatException.</summary>
        public static BigInteger ParseDuration(string s)
        {
            Match m = s == null ? Match.Empty : DurationRx.Match(s);
            if (!m.Success) throw new FormatException("not an Earth Metric Time duration: '" + s + "'");
            string n = m.Groups[2].Value, f = m.Groups[3].Value;
            if (n.Length > 1 && n[0] == '0') throw new FormatException("non-canonical duration");
            int mult = m.Groups[4].Value == "d" ? 1 : m.Groups[4].Value == "md" ? 1000 : 1_000_000;
            BigInteger ns = Earliest(Digits(n + f), mult * Pow10(f.Length));
            return m.Groups[1].Length > 0 ? -ns : ns;
        }

        private static readonly string[] Ones = "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen".Split(' ');
        private static readonly string[] Tens = "_ _ twenty thirty forty fifty sixty seventy eighty ninety".Split(' ');

        /// <summary>English spoken form of a three-digit time: 534 -> "five thirty-four E M T".</summary>
        public static string Spoken(int millidays)
        {
            if (millidays < 0 || millidays > 999) throw new ArgumentOutOfRangeException(nameof(millidays));
            int h = millidays / 100, r = millidays % 100;
            string tail = r == 0 ? "hundred"
                : r < 10 ? "oh " + Ones[r]
                : r < 20 ? Ones[r]
                : Tens[r / 10] + (r % 10 != 0 ? "-" + Ones[r % 10] : "");
            return Ones[h] + " " + tail + " E M T";
        }

        /// <summary>The spoken time of an instant (decimals of a milliday are not spoken).</summary>
        public static string SpokenAt(BigInteger unixNs) => Spoken((int)(FloorMod(unixNs, NsPerDayBig) * 1000 / NsPerDayBig));

        // ---------- weeks, quarters and dates in words (SPEC section 3a, English) ----------

        public static readonly string[] WeekdayNames = { "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday" };
        private static readonly string[] Seasons = { "Winter", "Spring", "Summer", "Fall" };
        private const string WY = "(-?[0-9]{4,})", WD = "(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)", ORD = "([1-9][0-9]?)(st|nd|rd|th)";
        private static readonly (string Kind, Regex Rx)[] WordsRx =
        {
            ("day", new Regex(@"\A" + WY + @" day ([0-9]{3})\z", RegexOptions.CultureInvariant)),
            ("quarter", new Regex(@"\Athe " + ORD + " " + WD + " of Q([1-4]) " + WY + @"\z", RegexOptions.CultureInvariant)),
            ("season", new Regex(@"\Athe " + ORD + " " + WD + " of (Winter|Spring|Summer|Fall|Autumn) " + WY + @"\z", RegexOptions.CultureInvariant)),
            ("year", new Regex(@"\Athe " + ORD + " " + WD + " of " + WY + @"\z", RegexOptions.CultureInvariant)),
            ("week", new Regex(@"\A" + WD + " of week ([1-9][0-9]?), " + WY + @"\z", RegexOptions.CultureInvariant)),
            ("leap", new Regex(@"\Aleap " + WD + " " + WY + @"\z", RegexOptions.CultureInvariant)),
        };

        public static string Ordinal(int n)
        {
            int t = n % 100, u = n % 10;
            return n.ToString(CultureInfo.InvariantCulture) + (t >= 10 && t <= 20 ? "th" : u == 1 ? "st" : u == 2 ? "nd" : u == 3 ? "rd" : "th");
        }

        /// <summary>Written-out form. style: day, quarter, season, year, week or display.</summary>
        public static string Words(BigInteger weekYear, int day, string style = "quarter")
        {
            if (day < 0 || day >= WeekYearLength(weekYear)) throw new ArgumentOutOfRangeException(nameof(day), "day out of range for year");
            bool leap = day >= 364;
            string wd = WeekdayNames[day % 7], y = FmtWeekYear(weekYear);
            int isoWeek = day / 7 + 1, q = day / 91 + 1, wq = day % 91 / 7 + 1;
            switch (style)
            {
                case "day": return y + " day " + day.ToString("000", CultureInfo.InvariantCulture);
                case "display": return leap ? wd + " \u00b7 leap week" : wd + " \u00b7 week " + isoWeek + " \u00b7 Q" + q;
            }
            if (leap && (style == "quarter" || style == "season")) return "leap " + wd + " " + y;
            switch (style)
            {
                case "quarter": return "the " + Ordinal(wq) + " " + wd + " of Q" + q + " " + y;
                case "season": return "the " + Ordinal(wq) + " " + wd + " of " + Seasons[q - 1] + " " + y;
                case "year": return "the " + Ordinal(isoWeek) + " " + wd + " of " + y;
                case "week": return wd + " of week " + isoWeek + ", " + y;
            }
            throw new ArgumentException("unknown style", nameof(style));
        }

        public static string FormatWords(BigInteger unixNs, string style = "quarter")
        {
            EmtFields f = FromUnixNs(unixNs);
            return Words(f.WeekYear, f.Day, style);
        }

        private static BigInteger WordsYear(string t)
        {
            string digits = t.TrimStart('-');
            BigInteger v = BigInteger.Parse(digits, NumberStyles.None, CultureInfo.InvariantCulture);
            if ((t[0] == '-' && v.IsZero) || (digits.Length > 4 && digits[0] == '0')) throw new FormatException("non-canonical year");
            return t[0] == '-' ? -v : v;
        }

        /// <summary>Strict inverse of Words (not the display line). Throws FormatException.</summary>
        public static (BigInteger WeekYear, int Day) ParseWords(string s)
        {
            foreach (var (kind, rx) in WordsRx)
            {
                Match m = rx.Match(s ?? "");
                if (!m.Success) continue;
                string G(int i) => m.Groups[i].Value;
                BigInteger y;
                int d;
                switch (kind)
                {
                    case "day": y = WordsYear(G(1)); d = int.Parse(G(2), CultureInfo.InvariantCulture); break;
                    case "leap": y = WordsYear(G(2)); d = 364 + Array.IndexOf(WeekdayNames, G(1)); break;
                    case "week": y = WordsYear(G(3)); d = (int.Parse(G(2), CultureInfo.InvariantCulture) - 1) * 7 + Array.IndexOf(WeekdayNames, G(1)); break;
                    default:
                        int n = int.Parse(G(1), CultureInfo.InvariantCulture);
                        if (Ordinal(n) != G(1) + G(2)) throw new FormatException("wrong ordinal suffix");
                        int w = Array.IndexOf(WeekdayNames, G(3));
                        if (kind == "year") { y = WordsYear(G(4)); d = (n - 1) * 7 + w; break; }
                        int q = kind == "quarter" ? int.Parse(G(4), CultureInfo.InvariantCulture) - 1 : G(4) == "Autumn" ? 3 : Array.IndexOf(Seasons, G(4));
                        y = WordsYear(G(5));
                        if (n > 13) throw new FormatException("a quarter has 13 weeks");
                        d = q * 91 + (n - 1) * 7 + w;
                        break;
                }
                if (d < 0 || d >= WeekYearLength(y)) throw new FormatException("no such day in that year");
                return (y, d);
            }
            throw new FormatException("not an Earth Metric Time date in words: '" + s + "'");
        }

        /// <summary>Day number of the nth (1-13, or -1..-13 from the end) given weekday (1 = Monday) of a quarter (1-4).</summary>
        public static int NthWeekdayOfQuarter(int quarterNumber, int n, int isoWeekday)
        {
            if (quarterNumber < 1 || quarterNumber > 4 || isoWeekday < 1 || isoWeekday > 7 || n == 0 || n < -13 || n > 13)
                throw new ArgumentOutOfRangeException(nameof(n));
            return (quarterNumber - 1) * 91 + (n > 0 ? n - 1 : 13 + n) * 7 + isoWeekday - 1;
        }

        /// <summary>Day number of the nth (1..52/53, or negative) given weekday of a week-year.</summary>
        public static int NthWeekdayOfYear(BigInteger weekYear, int n, int isoWeekday)
        {
            int weeks = WeekYearLength(weekYear) / 7;
            if (isoWeekday < 1 || isoWeekday > 7 || n == 0 || n < -weeks || n > weeks) throw new ArgumentOutOfRangeException(nameof(n));
            return (n > 0 ? n - 1 : weeks + n) * 7 + isoWeekday - 1;
        }

        /// <summary>Start (00:00 UTC) of the next nth-weekday-of-the-quarter strictly after an instant.</summary>
        public static BigInteger NextQuarterly(BigInteger afterNs, int n, int isoWeekday)
        {
            BigInteger y = FromUnixNs(afterNs).WeekYear;
            for (BigInteger yy = y; yy <= y + 1; yy++)
                for (int q = 1; q <= 4; q++)
                {
                    BigInteger t = ToUnixNs(yy, NthWeekdayOfQuarter(q, n, isoWeekday), 0);
                    if (t > afterNs) return t;
                }
            throw new InvalidOperationException("unreachable");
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
