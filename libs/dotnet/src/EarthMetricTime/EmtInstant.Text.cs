using System;
using System.Globalization;
using System.Numerics;
using System.Text.RegularExpressions;

namespace EarthMetricTime
{
    public readonly partial struct EmtInstant
    {
        private static readonly CultureInfo Inv = CultureInfo.InvariantCulture;

        private static readonly long[] Pow10 =
        {
            1L, 10L, 100L, 1_000L, 10_000L, 100_000L, 1_000_000L, 10_000_000L, 100_000_000L, 1_000_000_000L,
            10_000_000_000L, 100_000_000_000L, 1_000_000_000_000L, 10_000_000_000_000L, 100_000_000_000_000L,
            1_000_000_000_000_000L, 10_000_000_000_000_000L, 100_000_000_000_000_000L, 1_000_000_000_000_000_000L,
        };

        // [0-9] (never \d, which matches every Unicode digit) and \A…\z (never $, which allows a trailing newline).
        private const RegexOptions Opts = RegexOptions.CultureInvariant | RegexOptions.Compiled;
        // The patterns are linear, so no timeout is needed; passing it explicitly means a host-wide
        // REGEX_DEFAULT_MATCH_TIMEOUT cannot make TryParse throw RegexMatchTimeoutException.
        private static Regex Rx(string pattern) => new Regex(pattern, Opts, Regex.InfiniteMatchTimeout);
        private static readonly Regex StampRegex = Rx(@"\A(-?)([0-9]{4,})(@|emt)([0-9]{3})(?:\.([0-9]{1,18}))?\z");
        private static readonly Regex MjdRegex = Rx(@"\A(?:mjd|MJD ?)(-?)([0-9]+)(?:\.([0-9]{1,18}))?\z");
        private static readonly Regex TimeRegex = Rx(@"\A([0-9]{3})(?:\.([0-9]{1,15}))?(?:emt| EMT)\z");

        // ------------------------------------------------------------------ formatting (always truncated)

        private static void CheckPrecision(int precision, int min)
        {
            if (precision < min || precision > EmtCalendar.MaxFractionDigits)
                throw new ArgumentOutOfRangeException(nameof(precision), precision,
                    "Precision must be between " + min.ToString(Inv) + " and 18 digits.");
        }

        /// <summary>floor(nsOfDay × 10^precision / day), zero-padded to <paramref name="precision"/> digits.</summary>
        internal static string FractionDigits(long nsOfDay, int precision)
        {
            if (precision == 0) return string.Empty;
            string s = precision <= 5
                ? (nsOfDay * Pow10[precision] / D).ToString(Inv)                       // < 8.64e18, fits
                : (new BigInteger(nsOfDay) * Pow10[precision] / BigD).ToString(Inv);
            return s.PadLeft(precision, '0');
        }

        internal static string FormatWeekYear(long weekYear) =>
            (weekYear < 0 ? "-" : string.Empty) + Math.Abs(weekYear).ToString("D4", Inv);

        private string Stamp(int precision, string separator)
        {
            CheckPrecision(precision, 0);
            Deconstruct(out int weekYear, out int day, out long ns);
            string s = FormatWeekYear(weekYear) + separator + day.ToString("D3", Inv);
            return precision == 0 ? s : s + "." + FractionDigits(ns, precision);
        }

        /// <summary>The canonical stamp, <c>2026@346.53412</c>. Precision 0 gives the date alone.</summary>
        public string ToStamp(int precision = 5) => Stamp(precision, "@");

        /// <summary>The date alone, <c>2026@346</c>.</summary>
        public string ToDate() => Stamp(0, "@");

        /// <summary><c>2026emt346.53412</c>: the only fallback where <c>@</c> is not allowed.</summary>
        public string ToRestricted(int precision = 5) => Stamp(precision, "emt");

        /// <summary><c>2026%40346.53412</c>: for use inside a URL path or query (never directly after <c>//</c>).</summary>
        public string ToUrl(int precision = 5) => Stamp(precision, "%40");

        /// <summary><c>@346.534</c>: DISPLAY ONLY (year implied). Never stored, exchanged or parsed.</summary>
        public string ToShort(int precision = 3)
        {
            CheckPrecision(precision, 0);
            string s = "@" + Day.ToString("D3", Inv);
            return precision == 0 ? s : s + "." + FractionDigits(_nsOfDay, precision);
        }

        /// <summary>The time alone, <c>534emt</c> or <c>534.12emt</c>: millidays, then decimals of a milliday. Precision ≥ 3.</summary>
        public string ToTime(int precision = 3) => FormatTimeOfDay(_nsOfDay, precision);

        /// <summary>A clock face, <c>.534</c>. Displays only.</summary>
        public string ToClock(int precision = 3)
        {
            CheckPrecision(precision, 1);
            return "." + FractionDigits(_nsOfDay, precision);
        }

        /// <summary>The Modified Julian Date, <c>mjd61384.53412</c>: a signed real number truncated toward minus infinity.</summary>
        public string ToMjd(int precision = 5)
        {
            CheckPrecision(precision, 0);
            BigInteger pow = Pow10[precision];
            BigInteger units = new BigInteger(MjdDay) * pow + new BigInteger(_nsOfDay) * pow / BigD;   // floor: second term ≥ 0
            string sign = units.Sign < 0 ? "-" : string.Empty;
            BigInteger whole = BigInteger.DivRem(BigInteger.Abs(units), pow, out BigInteger frac);
            string s = "mjd" + sign + whole.ToString(Inv);
            return precision == 0 ? s : s + "." + frac.ToString(Inv).PadLeft(precision, '0');
        }

        /// <summary>Formats nanoseconds of a day as a time alone (<c>534emt</c>).</summary>
        public static string FormatTimeOfDay(long nanosecondOfDay, int precision = 3)
        {
            if (nanosecondOfDay < 0 || nanosecondOfDay >= D)
                throw new ArgumentOutOfRangeException(nameof(nanosecondOfDay), nanosecondOfDay, "Time of day out of range.");
            CheckPrecision(precision, 3);
            string d = FractionDigits(nanosecondOfDay, precision);
            return d.Substring(0, 3) + (precision > 3 ? "." + d.Substring(3) : string.Empty) + "emt";
        }

        /// <summary>The canonical stamp with 5 fraction digits, <c>2026@346.53412</c>.</summary>
        public override string ToString() => ToStamp();

        /// <summary>
        /// Format strings: a letter and an optional digit count. <c>S</c> stamp (default 5; <c>G</c> or empty is <c>S5</c>),
        /// <c>D</c> date, <c>R</c> restricted, <c>U</c> URL, <c>T</c> time alone (default 3), <c>C</c> clock face (3),
        /// <c>X</c> short stamp (3, display only), <c>M</c> MJD (5). E.g. <c>"S3"</c>, <c>"T5"</c>, <c>"M0"</c>.
        /// The format provider is ignored: EMT is written the same way in every culture.
        /// </summary>
        public string ToString(string? format, IFormatProvider? formatProvider = null)
        {
            if (string.IsNullOrEmpty(format) || format == "G") return ToStamp();
            int precision = -1;
            if (format!.Length > 1)
            {
                string digits = format.Substring(1);
                if (digits.Length > 2 || (digits.Length == 2 && digits[0] == '0')
                    || !int.TryParse(digits, NumberStyles.None, Inv, out precision))
                    throw new FormatException("Unknown EMT format string '" + format + "'.");
            }
            try
            {
                switch (format[0])
                {
                    case 'S': return ToStamp(precision < 0 ? 5 : precision);
                    case 'D': if (precision > 0) break; return ToDate();
                    case 'R': return ToRestricted(precision < 0 ? 5 : precision);
                    case 'U': return ToUrl(precision < 0 ? 5 : precision);
                    case 'T': return ToTime(precision < 0 ? 3 : precision);
                    case 'C': return ToClock(precision < 0 ? 3 : precision);
                    case 'X': return ToShort(precision < 0 ? 3 : precision);
                    case 'M': return ToMjd(precision < 0 ? 5 : precision);
                }
            }
            catch (ArgumentOutOfRangeException e)
            {
                throw new FormatException("Unsupported precision in EMT format string '" + format + "'.", e);
            }
            throw new FormatException("Unknown EMT format string '" + format + "'.");
        }

#if NET8_0_OR_GREATER
        /// <inheritdoc/>
        public bool TryFormat(Span<char> destination, out int charsWritten, ReadOnlySpan<char> format, IFormatProvider? provider)
        {
            string s = ToString(format.Length == 0 ? null : format.ToString(), provider);
            if (s.AsSpan().TryCopyTo(destination))
            {
                charsWritten = s.Length;
                return true;
            }
            charsWritten = 0;
            return false;
        }
#endif

        // ------------------------------------------------------------------ dates in words (SPEC §3a)

        /// <summary>
        /// This instant's day written out in English (SPEC §3a): "the 11th Thursday of Q4 2026" by default; see
        /// <see cref="EmtWordsStyle"/> for "2026 day 346", "the 11th Thursday of Fall 2026", "the 50th Thursday of 2026",
        /// "Thursday of week 50, 2026" and the display line "Thursday · week 50 · Q4". Read back with <see cref="EmtWords.Parse"/>.
        /// </summary>
        public string ToWords(EmtWordsStyle style = EmtWordsStyle.Quarter)
        {
            Deconstruct(out int weekYear, out int day, out _);
            return EmtWords.Format(weekYear, day, style);
        }

        /// <summary>00:00 UTC of a day written in words (any style <see cref="EmtWords.Parse"/> reads).</summary>
        public static bool TryParseWords(string? s, out EmtInstant result)
        {
            result = default;
            if (!EmtWords.TryParse(s, out int weekYear, out int day)) return false;
            result = new EmtInstant(EmtCalendar.YearStartUnchecked(weekYear) + day, 0);
            return true;
        }

        /// <summary>00:00 UTC of a day written in words, e.g. <c>ParseWords("the 11th Thursday of Q4 2026")</c> is <c>2026@346</c>.</summary>
        /// <exception cref="FormatException">Not exactly one of the written forms, or names a day that does not exist.</exception>
        public static EmtInstant ParseWords(string s)
        {
            (int weekYear, int day) = EmtWords.Parse(s);
            return new EmtInstant(EmtCalendar.YearStartUnchecked(weekYear) + day, 0);
        }

        // ------------------------------------------------------------------ spoken English (SPEC §3, optional)

        private static readonly string[] Ones =
        {
            "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
            "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen",
        };
        private static readonly string[] Tens = { "", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety" };

        /// <summary>
        /// The English spoken form of a three-digit time: <c>534</c> is "five thirty-four E M T". The first digit as a
        /// word, then the last two digits as a number; a final <c>00</c> is "hundred" (<c>000</c> "zero hundred"),
        /// <c>0n</c> is "oh n" (<c>505</c> "five oh five"). The suffix is always said. English only, whatever the culture.
        /// </summary>
        /// <exception cref="ArgumentOutOfRangeException">Not in 0–999.</exception>
        public static string SpokenTime(int millidays)
        {
            if (millidays < 0 || millidays > 999)
                throw new ArgumentOutOfRangeException(nameof(millidays), millidays, "Millidays must be between 0 and 999.");
            int h = millidays / 100, r = millidays % 100;
            string tail;
            if (r == 0) tail = "hundred";
            else if (r < 10) tail = "oh " + Ones[r];
            else if (r < 20) tail = Ones[r];
            else tail = Tens[r / 10] + (r % 10 != 0 ? "-" + Ones[r % 10] : string.Empty);
            return Ones[h] + " " + tail + " E M T";
        }

        /// <summary>The spoken English form of this instant's time of day, truncated to the milliday like
        /// <c>ToTime(3)</c>: "five thirty-four E M T". See <see cref="SpokenTime(int)"/>.</summary>
        public string ToSpoken() => SpokenTime((int)(_nsOfDay / 86_400_000_000L));

        // ------------------------------------------------------------------ parsing (strict)

        /// <summary>
        /// The parse rule of SPEC §3 (draft 2). A written value names the interval [units, units + 1) / scale days.
        /// Returns, in nanoseconds, the EARLIEST instant inside it that is a multiple of <paramref name="resolutionNs"/>;
        /// if the interval is narrower than the resolution and contains none, the floor of its start at that resolution.
        /// With resolution 1 this is <c>_earliest</c> of the reference implementation.
        /// </summary>
        internal static BigInteger Earliest(BigInteger units, BigInteger scale, long resolutionNs)
        {
            BigInteger den = scale * resolutionNs;
            BigInteger floor = EmtCalendar.FloorDiv(units * BigD, den, out BigInteger rem);
            BigInteger c = rem.IsZero ? floor : floor + BigInteger.One;         // ceiling of the interval start
            return (c * den < (units + BigInteger.One) * BigD ? c : floor) * resolutionNs;
        }

        private static long FractionToNanoseconds(string digits, long resolutionNs)
        {
            if (digits.Length == 0) return 0;
            BigInteger n = BigInteger.Parse(digits, NumberStyles.None, Inv);
            return (long)Earliest(n, BigInteger.Pow(10, digits.Length), resolutionNs);
        }

        /// <summary>
        /// Strictly parses a stamp (<c>2026@346.534</c>), the restricted form (<c>2026emt346.534</c>) or a day count
        /// (<c>mjd61384.534</c>, <c>MJD 61384.534</c>). The text names an interval of 10^-p day; the result is the
        /// earliest nanosecond inside it (for up to 11 digits that is simply its start), or the floor of its start
        /// when the interval is narrower than a nanosecond and contains none. Hence
        /// <c>Parse(t.ToStamp(p)).ToStamp(p) == t.ToStamp(p)</c> always, and <c>Parse(t.ToStamp(p)) == t</c> for p ≥ 14.
        /// </summary>
        public static bool TryParse(string? s, out EmtInstant result) => TryParseCore(s, 1L, out result);

        /// <summary>The parser, at a resolution of <paramref name="resolutionNs"/> nanoseconds (1, or 100 for .NET ticks).
        /// Day starts and the MJD origin are multiples of both, so the rule is applied to the fraction alone.</summary>
        private static bool TryParseCore(string? s, long resolutionNs, out EmtInstant result)
        {
            result = default;
            if (s is null) return false;

            Match m = StampRegex.Match(s);
            if (m.Success)
            {
                bool negative = m.Groups[1].Length > 0;
                string y = m.Groups[2].Value;
                if (y.Length > 4 && y[0] == '0') return false;               // non-canonical year
                if (y.Length > 9) return false;                              // beyond the supported range
                int year = int.Parse(y, NumberStyles.None, Inv);
                if (negative && year == 0) return false;                     // -0000
                if (negative) year = -year;
                int day = int.Parse(m.Groups[4].Value, NumberStyles.None, Inv);
                if (day >= EmtCalendar.YearLengthUnchecked(year)) return false;
                long ns = m.Groups[5].Success ? FractionToNanoseconds(m.Groups[5].Value, resolutionNs) : 0;
                result = new EmtInstant(EmtCalendar.YearStartUnchecked(year) + day, ns);
                return true;
            }

            m = MjdRegex.Match(s);
            if (m.Success)
            {
                bool negative = m.Groups[1].Length > 0;
                string n = m.Groups[2].Value;
                string f = m.Groups[3].Success ? m.Groups[3].Value : string.Empty;
                if (n.Length > 1 && n[0] == '0') return false;               // non-canonical day count
                if (n.Length > 13) return false;                             // beyond the supported range
                BigInteger units = BigInteger.Parse(n + f, NumberStyles.None, Inv);
                if (negative)
                {
                    if (units.IsZero) return false;                          // negative zero
                    units = -units;
                }
                BigInteger mjdNs = Earliest(units, BigInteger.Pow(10, f.Length), resolutionNs);
                return TryFromUnixNanoseconds(mjdNs - new BigInteger(EmtCalendar.MjdOfUnixEpoch) * BigD, out result);
            }
            return false;
        }

        /// <summary>
        /// Parses a stamp, restricted form or day count straight to a <see cref="DateTimeOffset"/> (offset zero), applying
        /// the parse rule at the 100 ns resolution of .NET ticks: the earliest tick inside the written interval, or the
        /// floor of its start when the interval (13 or more digits) contains no tick. Use this rather than
        /// <c>Parse(s).ToDateTimeOffset()</c>, which truncates a nanosecond result and can fall just below the interval.
        /// False if the text is invalid or outside years 0001–9999.
        /// </summary>
        public static bool TryParseDateTimeOffset(string? s, out DateTimeOffset value)
        {
            value = default;
            return TryParseCore(s, 100L, out EmtInstant t) && t.TryToDateTimeOffset(out value);
        }

        /// <summary>See <see cref="TryParseDateTimeOffset"/>.</summary>
        /// <exception cref="FormatException">Not an Earth Metric Time string.</exception>
        /// <exception cref="OverflowException">Outside Gregorian years 0001–9999.</exception>
        public static DateTimeOffset ParseDateTimeOffset(string s)
        {
            if (s is null) throw new ArgumentNullException(nameof(s));
            if (!TryParseCore(s, 100L, out EmtInstant t))
                throw new FormatException("Not an Earth Metric Time string: '" + s + "'.");
            return t.ToDateTimeOffset();
        }

        /// <summary>Strictly parses a stamp, restricted form or day count. See <see cref="TryParse(string, out EmtInstant)"/>.</summary>
        /// <exception cref="FormatException">The text is not exactly one of those forms, or names a day that does not exist.</exception>
        public static EmtInstant Parse(string s)
        {
            if (s is null) throw new ArgumentNullException(nameof(s));
            if (!TryParse(s, out EmtInstant result))
                throw new FormatException("Not an Earth Metric Time string: '" + s + "'.");
            return result;
        }

        /// <summary>Like <see cref="TryParse(string, out EmtInstant)"/> but also accepts the URL spelling <c>2026%40346.534</c>.</summary>
        public static bool TryParseUrl(string? s, out EmtInstant result)
        {
            if (s is null) { result = default; return false; }
            int i = s.IndexOf("%40", StringComparison.Ordinal);
            if (i >= 0) s = s.Substring(0, i) + "@" + s.Substring(i + 3);    // first occurrence only
            return TryParse(s, out result);
        }

        /// <summary>Like <see cref="Parse(string)"/> but also accepts the URL spelling <c>2026%40346.534</c>.</summary>
        public static EmtInstant ParseUrl(string s)
        {
            if (s is null) throw new ArgumentNullException(nameof(s));
            if (!TryParseUrl(s, out EmtInstant result))
                throw new FormatException("Not an Earth Metric Time string: '" + s + "'.");
            return result;
        }

        /// <summary>Strictly parses a time alone (<c>534emt</c>, <c>534.12emt</c>, <c>534 EMT</c>) to nanoseconds of the day.
        /// A time alone is not an instant.</summary>
        public static bool TryParseTimeOfDay(string? s, out long nanosecondOfDay)
        {
            nanosecondOfDay = 0;
            if (s is null) return false;
            Match m = TimeRegex.Match(s);
            if (!m.Success) return false;
            nanosecondOfDay = FractionToNanoseconds(m.Groups[1].Value + (m.Groups[2].Success ? m.Groups[2].Value : string.Empty), 1L);
            return true;
        }

        /// <summary>Strictly parses a time alone to nanoseconds of the day.</summary>
        /// <exception cref="FormatException">The text is not a time alone.</exception>
        public static long ParseTimeOfDay(string s)
        {
            if (s is null) throw new ArgumentNullException(nameof(s));
            if (!TryParseTimeOfDay(s, out long ns))
                throw new FormatException("Not an Earth Metric Time time of day: '" + s + "'.");
            return ns;
        }

        /// <summary>
        /// True when the text has the exact shape of a stamp (it need not name an existing day). Use it to keep
        /// stamps out of e-mail validators and auto-linkers: a stamp looks like an e-mail address (SPEC §4).
        /// </summary>
        public static bool LooksLikeStamp(string? s) => s != null && StampRegex.IsMatch(s) && s.IndexOf('@') >= 0;

#if NET8_0_OR_GREATER
        /// <summary><see cref="IParsable{TSelf}"/>: the provider is ignored, parsing is culture-independent and strict.</summary>
        public static EmtInstant Parse(string s, IFormatProvider? provider) => Parse(s);

        /// <summary><see cref="IParsable{TSelf}"/>: the provider is ignored, parsing is culture-independent and strict.</summary>
        public static bool TryParse(string? s, IFormatProvider? provider, out EmtInstant result) => TryParse(s, out result);
#endif
    }
}
