using System;
using System.Globalization;
using System.Numerics;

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
    }

    /// <summary>An exact length of time in nanoseconds, written in decimal days (<c>0.062d</c>, <c>62.5md</c>, <c>10ud</c>).
    /// There is no year-length unit.</summary>
    public readonly struct EmtDuration : IEquatable<EmtDuration>, IComparable<EmtDuration>, IFormattable
    {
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
        public static EmtDuration FromMillidays(long millidays) => new EmtDuration(new BigInteger(millidays) * 86_400_000_000L);
        /// <summary>A microday is exactly 86.4 milliseconds.</summary>
        public static EmtDuration FromMicrodays(long microdays) => new EmtDuration(new BigInteger(microdays) * 86_400_000L);
        /// <summary>Exact: a tick is 100 ns.</summary>
        public static EmtDuration FromTimeSpan(TimeSpan value) => new EmtDuration(new BigInteger(value.Ticks) * 100);

        /// <summary>To a <see cref="TimeSpan"/>, truncated toward zero to the 100 ns tick.</summary>
        /// <exception cref="OverflowException">Beyond the range of TimeSpan (about ±29 000 years).</exception>
        public TimeSpan ToTimeSpan() => new TimeSpan(checked((long)(Nanoseconds / 100)));

        /// <summary>
        /// Writes the duration with a fixed number of decimals, truncated toward zero:
        /// <c>0.062d</c>, <c>62.5md</c>, <c>62500ud</c>. Microdays are written with the ASCII suffix <c>ud</c>.
        /// </summary>
        public string ToString(EmtDurationUnit unit, int precision = 3)
        {
            if (precision < 0 || precision > EmtCalendar.MaxFractionDigits)
                throw new ArgumentOutOfRangeException(nameof(precision), precision, "Precision must be between 0 and 18 digits.");
            long perDay; string suffix;
            switch (unit)
            {
                case EmtDurationUnit.Days: perDay = 1; suffix = "d"; break;
                case EmtDurationUnit.Millidays: perDay = 1_000; suffix = "md"; break;
                case EmtDurationUnit.Microdays: perDay = 1_000_000; suffix = "ud"; break;
                default: throw new ArgumentOutOfRangeException(nameof(unit));
            }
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

        /// <summary>Format strings: <c>d</c>, <c>md</c> or <c>ud</c> followed by an optional digit count
        /// (<c>"d6"</c>, <c>"md1"</c>, <c>"ud0"</c>); default precision 3. The provider is ignored.</summary>
        public string ToString(string? format, IFormatProvider? formatProvider)
        {
            if (string.IsNullOrEmpty(format) || format == "G") return ToString();
            EmtDurationUnit unit; int skip;
            if (format!.StartsWith("md", StringComparison.Ordinal)) { unit = EmtDurationUnit.Millidays; skip = 2; }
            else if (format.StartsWith("ud", StringComparison.Ordinal)) { unit = EmtDurationUnit.Microdays; skip = 2; }
            else if (format.StartsWith("d", StringComparison.Ordinal)) { unit = EmtDurationUnit.Days; skip = 1; }
            else throw new FormatException("Unknown EMT duration format string '" + format + "'.");
            int precision = 3;
            string digits = format.Substring(skip);
            if (digits.Length > 0 && (digits.Length > 2
                || !int.TryParse(digits, NumberStyles.None, CultureInfo.InvariantCulture, out precision)
                || precision > EmtCalendar.MaxFractionDigits))
                throw new FormatException("Unknown EMT duration format string '" + format + "'.");
            return ToString(unit, precision);
        }

        public bool Equals(EmtDuration other) => Nanoseconds == other.Nanoseconds;
        public override bool Equals(object? obj) => obj is EmtDuration other && Equals(other);
        public override int GetHashCode() => Nanoseconds.GetHashCode();
        public int CompareTo(EmtDuration other) => Nanoseconds.CompareTo(other.Nanoseconds);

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
