using System;
using System.Globalization;
using System.Numerics;
using System.Text.Json.Serialization;
using System.Text.RegularExpressions;

namespace EarthMetricTime
{
    /// <summary>The unit a duration is written in.</summary>
    public enum EmtDurationUnit
    {
        /// <summary>Decimal days, suffix <c>d</c>.</summary>
        Days = 0,
        /// <summary>Millidays (86.4 s), suffix <c>md</c>.</summary>
        Millidays = 1,
        /// <summary>Microdays (86.4 ms), suffix <c>ud</c>.</summary>
        Microdays = 2,
        /// <summary>Decidays (2 h 24 min), suffix <c>dd</c> (draft 7).</summary>
        Decidays = 3,
        /// <summary>Centidays (14 min 24 s), suffix <c>cd</c> (draft 7).</summary>
        Centidays = 4,
    }

    /// <summary>The style of a duration written in words (SPEC §3b).</summary>
    public enum EmtDurationWordsStyle
    {
        /// <summary>The everyday form: <c>day</c>/<c>days</c>, then <c>deci</c>, <c>centi</c>, <c>milli</c>, <c>micro</c>
        /// with no plural ("2 centi").</summary>
        Short = 0,
        /// <summary>The formal form: "1 deciday", "2 centidays", "0.5 days".</summary>
        Formal = 1,
    }

    /// <summary>The five named units of duration (SPEC §3b), in integer nanoseconds.</summary>
    public static class EmtUnits
    {
        /// <summary>A day, symbol <c>d</c>: 86 400 000 000 000 ns (24 h).</summary>
        public const long Day = 86_400_000_000_000L;
        /// <summary>A deciday ("deci"), symbol <c>dd</c>: 8 640 000 000 000 ns (2 h 24 min).</summary>
        public const long Deciday = Day / 10;
        /// <summary>A centiday ("centi"), symbol <c>cd</c>: 864 000 000 000 ns (14 min 24 s).</summary>
        public const long Centiday = Day / 100;
        /// <summary>A milliday ("milli"), symbol <c>md</c>: 86 400 000 000 ns (86.4 s).</summary>
        public const long Milliday = Day / 1_000;
        /// <summary>A microday ("micro"), symbol <c>ud</c> (also read as <c>µd</c>): 86 400 000 ns (0.0864 s).</summary>
        public const long Microday = Day / 1_000_000;

        /// <summary>The size of a unit in nanoseconds.</summary>
        public static long Nanoseconds(EmtDurationUnit unit) => Day / EmtDuration.PerDay(unit);

        /// <summary>The written symbol of a unit: <c>d</c>, <c>dd</c>, <c>cd</c>, <c>md</c> or <c>ud</c>.</summary>
        public static string Symbol(EmtDurationUnit unit) => EmtDuration.Suffix(unit);
    }

    /// <summary>An exact length of time in nanoseconds, written in decimal days (<c>0.062d</c>, <c>62.5md</c>, <c>10ud</c>).
    /// There is no year-length unit. Serialises to JSON as a lossless string of decimal days
    /// (<see cref="EmtDurationJsonConverter"/>).</summary>
    [JsonConverter(typeof(EmtDurationJsonConverter))]
    public readonly struct EmtDuration : IEquatable<EmtDuration>, IComparable<EmtDuration>, IComparable, IFormattable
#if NET8_0_OR_GREATER
        , IParsable<EmtDuration>
#endif
    {
        // [0-9], never \d (which matches every Unicode digit); \z, never $ (which allows a trailing newline).
        private static readonly Regex DurationRegex = new Regex(
            @"\A(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|dd|cd|md|ud|\u00B5d)\z", RegexOptions.CultureInvariant | RegexOptions.Compiled,
            Regex.InfiniteMatchTimeout);

        /// <summary>
        /// The longest integer part the parsers accept: 30 digits, about 10^30 days (10^24 in microdays), far beyond any
        /// instant this library can hold (±3.7 × 10^11 days). A library limit, like the ±999 999 999 week-year range. It
        /// keeps parsing linear: <c>BigInteger.Parse</c> is super-linear, and an unbounded integer part let one long
        /// string pin a CPU for seconds.
        /// </summary>
        public const int MaxIntegerDigits = 30;

        private static readonly BigInteger BigD = new BigInteger(EmtCalendar.NanosecondsPerDay);

        /// <summary>Signed nanoseconds.</summary>
        public BigInteger Nanoseconds { get; }

        private EmtDuration(BigInteger nanoseconds) => Nanoseconds = nanoseconds;

        public static EmtDuration Zero => default;
        public static EmtDuration FromNanoseconds(BigInteger nanoseconds) => new EmtDuration(nanoseconds);
        public static EmtDuration FromNanoseconds(long nanoseconds) => new EmtDuration(nanoseconds);
        public static EmtDuration FromDays(long days) => new EmtDuration(new BigInteger(days) * BigD);
        public static EmtDuration FromWeeks(long weeks) => new EmtDuration(new BigInteger(weeks) * BigD * 7);
        /// <summary>A milliday is exactly 86.4 seconds.</summary>
        /// <summary>A deciday is exactly 2 h 24 min.</summary>
        public static EmtDuration FromDecidays(long decidays) => new EmtDuration(new BigInteger(decidays) * EmtUnits.Deciday);
        /// <summary>A centiday is exactly 14 min 24 s.</summary>
        public static EmtDuration FromCentidays(long centidays) => new EmtDuration(new BigInteger(centidays) * EmtUnits.Centiday);
        public static EmtDuration FromMillidays(long millidays) => new EmtDuration(new BigInteger(millidays) * 86_400_000_000L);
        /// <summary>A microday is exactly 86.4 milliseconds.</summary>
        public static EmtDuration FromMicrodays(long microdays) => new EmtDuration(new BigInteger(microdays) * 86_400_000L);
        /// <summary>Exact: a tick is 100 ns.</summary>
        public static EmtDuration FromTimeSpan(TimeSpan value) => new EmtDuration(new BigInteger(value.Ticks) * 100);

        /// <summary>To a <see cref="TimeSpan"/>, truncated toward zero to the 100 ns tick.</summary>
        /// <exception cref="OverflowException">Beyond the range of TimeSpan (about ±29 000 years).</exception>
        public TimeSpan ToTimeSpan()
        {
            BigInteger ticks = Nanoseconds / 100;      // BigInteger division truncates toward zero
            if (ticks < long.MinValue || ticks > long.MaxValue)
                throw new OverflowException("The duration is beyond the range of TimeSpan.");
            return new TimeSpan((long)ticks);
        }

        /// <summary>
        /// Strict parser for a written duration, <c>-?DIGITS[.DIGITS](d|dd|cd|md|ud|µd)</c>: <c>0.0625d</c>, <c>2cd</c>, <c>62.5md</c>,
        /// <c>10ud</c>, <c>-1.5d</c>. No whitespace, no <c>+</c>, no leading zeros beyond a single <c>0</c>, at most 18
        /// fraction digits and at most <see cref="MaxIntegerDigits"/> (30) integer digits. The result is exact signed nanoseconds found by the same rule as for instants (SPEC §3,
        /// draft 5), applied to the magnitude: the smallest whole-nanosecond magnitude inside the written interval, or,
        /// if the interval holds none, the magnitude truncated toward zero. The sign is applied afterwards, so
        /// <c>-0d</c> is zero. Consequently <c>Parse(d.ToString(unit, p)).ToString(unit, p)</c> is the same text, and 14
        /// fraction digits of a day carry a nanosecond duration exactly. Culture-independent.
        /// </summary>
        public static bool TryParse(string? s, out EmtDuration result) => TryParseCore(s, 1, out result);

        /// <summary>The parser at a chosen resolution: the result is a multiple of <paramref name="resolutionNs"/>.</summary>
        private static bool TryParseCore(string? s, long resolutionNs, out EmtDuration result)
        {
            result = default;
            if (s is null || s.Length > MaxIntegerDigits + 22) return false;     // sign, '.', 18 digits, 2-letter unit
            Match m = DurationRegex.Match(s);
            if (!m.Success) return false;
            string n = m.Groups[2].Value;
            string f = m.Groups[3].Value;
            if (n.Length > 1 && n[0] == '0') return false;                      // non-canonical integer part
            if (n.Length > MaxIntegerDigits) return false;                      // library limit, see MaxIntegerDigits
            string unit = m.Groups[4].Value;
            long perDay = unit switch { "d" => 1, "dd" => 10, "cd" => 100, "md" => 1_000, _ => 1_000_000 };   // ud and µd
            BigInteger units = BigInteger.Parse(n + f, NumberStyles.None, CultureInfo.InvariantCulture);
            // the magnitude names the interval [units, units + 1) / scale days: earliest inside it, else its floor
            BigInteger ns = EmtInstant.Earliest(units, perDay * BigInteger.Pow(10, f.Length), resolutionNs);
            result = new EmtDuration(m.Groups[1].Length > 0 ? -ns : ns);
            return true;
        }

        /// <summary>See <see cref="TryParse(string, out EmtDuration)"/>.</summary>
        /// <exception cref="FormatException">The string is not a duration.</exception>
        public static EmtDuration Parse(string s)
        {
            if (s is null) throw new ArgumentNullException(nameof(s));
            if (!TryParse(s, out EmtDuration result))
                throw new FormatException("Not an Earth Metric Time duration: '" + s + "'.");
            return result;
        }

        /// <summary>The parsed duration as exact signed nanoseconds. Never overflows: the value is a BigInteger.</summary>
        public static BigInteger ParseNanoseconds(string s) => Parse(s).Nanoseconds;

        /// <summary>See <see cref="ParseNanoseconds"/>.</summary>
        public static bool TryParseNanoseconds(string? s, out BigInteger nanoseconds)
        {
            bool ok = TryParse(s, out EmtDuration d);
            nanoseconds = d.Nanoseconds;
            return ok;
        }

        /// <summary>
        /// Parses straight to a <see cref="TimeSpan"/>, applying the same rule at TimeSpan's own resolution, computed
        /// from the written digits: the smallest magnitude in whole 100 ns ticks inside the written interval, or, if
        /// the interval holds no whole tick, the magnitude truncated toward zero to the tick. (This is what
        /// <c>EmtInstant.ParseDateTimeOffset</c> does for instants. <c>Parse(s).ToTimeSpan()</c> would instead truncate
        /// the nanosecond result and can be one tick shorter.)
        /// </summary>
        /// <exception cref="FormatException">The string is not a duration.</exception>
        /// <exception cref="OverflowException">A valid duration beyond the range of TimeSpan (about ±10 675 199 days).</exception>
        public static TimeSpan ParseTimeSpan(string s)
        {
            if (s is null) throw new ArgumentNullException(nameof(s));
            if (!TryParseCore(s, 100, out EmtDuration d))
                throw new FormatException("Not an Earth Metric Time duration: '" + s + "'.");
            return d.ToTimeSpan();
        }

        /// <summary>False when the string is not a duration <b>or</b> does not fit a TimeSpan.</summary>
        public static bool TryParseTimeSpan(string? s, out TimeSpan result)
        {
            result = default;
            if (!TryParseCore(s, 100, out EmtDuration d)) return false;
            BigInteger ticks = d.Nanoseconds / 100;
            if (ticks < long.MinValue || ticks > long.MaxValue) return false;
            result = new TimeSpan((long)ticks);
            return true;
        }

#if NET8_0_OR_GREATER
        /// <summary><see cref="IParsable{TSelf}"/>: the provider is ignored, parsing is culture-independent and strict.</summary>
        public static EmtDuration Parse(string s, IFormatProvider? provider) => Parse(s);
        /// <summary><see cref="IParsable{TSelf}"/>: the provider is ignored, parsing is culture-independent and strict.</summary>
        public static bool TryParse(string? s, IFormatProvider? provider, out EmtDuration result) => TryParse(s, out result);
#endif

        /// <summary>
        /// Writes the duration with a fixed number of decimals, truncated toward zero:
        /// <c>0.062d</c>, <c>62.5md</c>, <c>62500ud</c>. Microdays are written with the ASCII suffix <c>ud</c>.
        /// </summary>
        public string ToString(EmtDurationUnit unit, int precision = 3)
        {
            if (precision < 0 || precision > EmtCalendar.MaxFractionDigits)
                throw new ArgumentOutOfRangeException(nameof(precision), precision, "Precision must be between 0 and 18 digits.");
            long perDay = PerDay(unit);
            string suffix = Suffix(unit);
            CultureInfo inv = CultureInfo.InvariantCulture;
            BigInteger pow = BigInteger.Pow(10, precision);
            BigInteger units = BigInteger.Abs(Nanoseconds) * perDay * pow / BigD;       // non-negative: truncation = floor
            BigInteger whole = BigInteger.DivRem(units, pow, out BigInteger frac);
            string s = (Nanoseconds.Sign < 0 && !units.IsZero ? "-" : string.Empty) + whole.ToString(inv);
            if (precision > 0) s += "." + frac.ToString(inv).PadLeft(precision, '0');
            return s + suffix;
        }

        /// <summary>Decimal days with three decimals, <c>0.062d</c>.</summary>
        public override string ToString() => ToString(EmtDurationUnit.Days, 3);

        internal static long PerDay(EmtDurationUnit unit) => unit switch
        {
            EmtDurationUnit.Days => 1, EmtDurationUnit.Decidays => 10, EmtDurationUnit.Centidays => 100,
            EmtDurationUnit.Millidays => 1_000, EmtDurationUnit.Microdays => 1_000_000,
            _ => throw new ArgumentOutOfRangeException(nameof(unit), unit, "Unknown duration unit."),
        };

        internal static string Suffix(EmtDurationUnit unit) => unit switch
        {
            EmtDurationUnit.Days => "d", EmtDurationUnit.Decidays => "dd", EmtDurationUnit.Centidays => "cd",
            EmtDurationUnit.Millidays => "md", EmtDurationUnit.Microdays => "ud",
            _ => throw new ArgumentOutOfRangeException(nameof(unit), unit, "Unknown duration unit."),
        };

        // ------------------------------------------------------------------ durations in words (SPEC §3b)

        private static readonly EmtDurationUnit[] LargestFirst =
            { EmtDurationUnit.Days, EmtDurationUnit.Decidays, EmtDurationUnit.Centidays, EmtDurationUnit.Millidays, EmtDurationUnit.Microdays };

        /// <summary>The largest unit of which the duration holds at least one whole; microdays below that.</summary>
        public EmtDurationUnit AutoUnit()
        {
            BigInteger mag = BigInteger.Abs(Nanoseconds);
            foreach (EmtDurationUnit u in LargestFirst)
                if (mag >= EmtUnits.Nanoseconds(u)) return u;
            return EmtDurationUnit.Microdays;
        }

        private static string Singular(EmtDurationUnit unit, EmtDurationWordsStyle style) => unit switch
        {
            EmtDurationUnit.Days => "day",
            EmtDurationUnit.Decidays => style == EmtDurationWordsStyle.Short ? "deci" : "deciday",
            EmtDurationUnit.Centidays => style == EmtDurationWordsStyle.Short ? "centi" : "centiday",
            EmtDurationUnit.Millidays => style == EmtDurationWordsStyle.Short ? "milli" : "milliday",
            _ => style == EmtDurationWordsStyle.Short ? "micro" : "microday",
        };

        private static string Plural(EmtDurationUnit unit, EmtDurationWordsStyle style) =>
            style == EmtDurationWordsStyle.Short && unit != EmtDurationUnit.Days ? Singular(unit, style) : Singular(unit, style) + "s";

        /// <summary>
        /// The duration in words (SPEC §3b): the number exactly as <see cref="ToString(EmtDurationUnit, int)"/> writes it
        /// (truncated toward zero, <paramref name="precision"/> decimals, default 0), a space, and the unit name. Short
        /// style: "2 centi", "1 deci", "3 days" (deci, centi, milli and micro have no plural). Formal style: "2 centidays",
        /// "1 deciday". The singular is used only when the number is exactly <c>1</c> or <c>-1</c> ("0.5 days", "1.0 days").
        /// <paramref name="unit"/> <c>null</c> (auto) picks the largest unit of which the duration holds one whole:
        /// 30 minutes is "2 centi", 3 hours "1 deci", 36 hours "1 day".
        /// </summary>
        public string ToWords(EmtDurationWordsStyle style = EmtDurationWordsStyle.Short, EmtDurationUnit? unit = null, int precision = 0)
        {
            if (style != EmtDurationWordsStyle.Short && style != EmtDurationWordsStyle.Formal)
                throw new ArgumentOutOfRangeException(nameof(style), style, "Unknown duration words style.");
            EmtDurationUnit u = unit ?? AutoUnit();
            string written = ToString(u, precision);
            string num = written.Substring(0, written.Length - Suffix(u).Length);
            bool one = num == "1" || num == "-1";
            return num + " " + (one ? Singular(u, style) : Plural(u, style));
        }

        private enum Number { One, Many, Any }

        private static readonly System.Collections.Generic.Dictionary<string, (string Symbol, Number Number)> WordUnits = BuildWordUnits();

        private static System.Collections.Generic.Dictionary<string, (string, Number)> BuildWordUnits()
        {
            var map = new System.Collections.Generic.Dictionary<string, (string, Number)>(StringComparer.Ordinal);
            foreach (EmtDurationUnit u in LargestFirst)
                foreach (EmtDurationWordsStyle st in new[] { EmtDurationWordsStyle.Formal, EmtDurationWordsStyle.Short })
                {
                    string one = Singular(u, st), many = Plural(u, st);
                    if (!map.ContainsKey(one)) map[one] = (Suffix(u), Number.One);
                    map[many] = (Suffix(u), many == one ? Number.Any : Number.Many);
                }
            return map;
        }

        private static readonly Regex WordsRegex = new Regex(@"\A(-?[0-9]+(?:\.[0-9]{1,18})?) ([a-z]+)\z",
            RegexOptions.CultureInvariant | RegexOptions.Compiled, Regex.InfiniteMatchTimeout);

        /// <summary>
        /// Strictly reads a duration in words, either style: "2 centi", "1 deciday", "0.5 days", "-2 centi". Exact
        /// spacing and lower case; a singular name only with the number exactly 1 or -1, a plural never with it; the short
        /// names have one form. The number follows the rules of <see cref="TryParse(string, out EmtDuration)"/>, and so does
        /// the result (the earliest nanosecond of the written interval).
        /// </summary>
        public static bool TryParseWords(string? s, out EmtDuration result)
        {
            result = default;
            if (s is null || s.Length > MaxIntegerDigits + 32) return false;
            Match m = WordsRegex.Match(s);
            if (!m.Success || !WordUnits.TryGetValue(m.Groups[2].Value, out var w)) return false;
            string num = m.Groups[1].Value;
            bool one = num == "1" || num == "-1";
            if ((w.Number == Number.One && !one) || (w.Number == Number.Many && one)) return false;
            return TryParse(num + w.Symbol, out result);
        }

        /// <summary>See <see cref="TryParseWords"/>.</summary>
        /// <exception cref="FormatException">Not a duration in words.</exception>
        public static EmtDuration ParseWords(string s)
        {
            if (s is null) throw new ArgumentNullException(nameof(s));
            if (!TryParseWords(s, out EmtDuration result))
                throw new FormatException("Not an Earth Metric Time duration in words: '" + s + "'.");
            return result;
        }

        /// <summary>Format strings: <c>d</c>, <c>dd</c>, <c>cd</c>, <c>md</c> or <c>ud</c> followed by an optional digit count
        /// (<c>"d6"</c>, <c>"md1"</c>, <c>"ud0"</c>); default precision 3. The provider is ignored.</summary>
        public string ToString(string? format, IFormatProvider? formatProvider)
        {
            if (string.IsNullOrEmpty(format) || format == "G") return ToString();
            EmtDurationUnit unit; int skip;
            if (format!.StartsWith("md", StringComparison.Ordinal)) { unit = EmtDurationUnit.Millidays; skip = 2; }
            else if (format.StartsWith("dd", StringComparison.Ordinal)) { unit = EmtDurationUnit.Decidays; skip = 2; }
            else if (format.StartsWith("cd", StringComparison.Ordinal)) { unit = EmtDurationUnit.Centidays; skip = 2; }
            else if (format.StartsWith("ud", StringComparison.Ordinal)) { unit = EmtDurationUnit.Microdays; skip = 2; }
            else if (format.StartsWith("d", StringComparison.Ordinal)) { unit = EmtDurationUnit.Days; skip = 1; }
            else throw new FormatException("Unknown EMT duration format string '" + format + "'.");
            int precision = 3;
            string digits = format.Substring(skip);
            if (digits.Length > 0 && (digits.Length > 2 || (digits.Length == 2 && digits[0] == '0')
                || !int.TryParse(digits, NumberStyles.None, CultureInfo.InvariantCulture, out precision)
                || precision > EmtCalendar.MaxFractionDigits))
                throw new FormatException("Unknown EMT duration format string '" + format + "'.");
            return ToString(unit, precision);
        }

        public bool Equals(EmtDuration other) => Nanoseconds == other.Nanoseconds;
        public override bool Equals(object? obj) => obj is EmtDuration other && Equals(other);
        public override int GetHashCode() => Nanoseconds.GetHashCode();
        public int CompareTo(EmtDuration other) => Nanoseconds.CompareTo(other.Nanoseconds);

        int IComparable.CompareTo(object? obj)
        {
            if (obj is null) return 1;
            if (obj is EmtDuration other) return CompareTo(other);
            throw new ArgumentException("Object must be an EmtDuration.", nameof(obj));
        }

        public static EmtDuration operator +(EmtDuration a, EmtDuration b) => new EmtDuration(a.Nanoseconds + b.Nanoseconds);
        public static EmtDuration operator -(EmtDuration a, EmtDuration b) => new EmtDuration(a.Nanoseconds - b.Nanoseconds);
        public static EmtDuration operator -(EmtDuration a) => new EmtDuration(-a.Nanoseconds);
        public static bool operator ==(EmtDuration a, EmtDuration b) => a.Equals(b);
        public static bool operator !=(EmtDuration a, EmtDuration b) => !a.Equals(b);
        public static bool operator <(EmtDuration a, EmtDuration b) => a.CompareTo(b) < 0;
        public static bool operator >(EmtDuration a, EmtDuration b) => a.CompareTo(b) > 0;
        public static bool operator <=(EmtDuration a, EmtDuration b) => a.CompareTo(b) <= 0;
        public static bool operator >=(EmtDuration a, EmtDuration b) => a.CompareTo(b) >= 0;
    }
}
