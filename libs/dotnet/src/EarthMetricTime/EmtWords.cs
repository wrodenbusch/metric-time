using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text.RegularExpressions;

namespace EarthMetricTime
{
    /// <summary>The written-out English forms of SPEC §3a, for 2026@346.</summary>
    public enum EmtWordsStyle
    {
        /// <summary>"2026 day 346" (year first, as in the stamp).</summary>
        Day = 0,
        /// <summary>"the 11th Thursday of Q4 2026"; in the leap week "leap Thursday 2026". The default.</summary>
        Quarter = 1,
        /// <summary>"the 11th Thursday of Fall 2026" (casual; Q1 Winter … Q4 Fall); in the leap week "leap Thursday 2026".</summary>
        Season = 2,
        /// <summary>"the 50th Thursday of 2026": the nth weekday of the week-year (the ordinal equals the ISO week).
        /// The reference calls this style <c>year</c>; the name avoids a bare "year" (SPEC naming rule).</summary>
        NthOfWeekYear = 3,
        /// <summary>"Thursday of week 50, 2026".</summary>
        Week = 4,
        /// <summary>The display line "Thursday · week 50 · Q4", or "Thursday · leap week". It names no year and is never parsed.</summary>
        Display = 5,
        /// <summary>"moon 13, day 11, 2026" (draft 7: thirteen four-week moons); in the leap week "leap Thursday 2026".</summary>
        Moon = 6,
    }

    /// <summary>
    /// The 1-based display labels of a day (SPEC §3a). Weeks, weekdays and quarters are labels and count from 1;
    /// the 0-based <see cref="EmtInstant.Week"/>, <see cref="EmtInstant.Weekday"/> and <see cref="EmtInstant.Quarter"/>
    /// remain for arithmetic.
    /// </summary>
    public readonly struct EmtLabels : IEquatable<EmtLabels>
    {
        internal EmtLabels(int day)
        {
            IsoWeek = day / 7 + 1;
            IsoWeekday = day % 7 + 1;
            IsLeapWeek = day >= 364;
            QuarterNumber = IsLeapWeek ? (int?)null : day / 91 + 1;
            WeekOfQuarter = IsLeapWeek ? (int?)null : day % 91 / 7 + 1;
            Moon = IsLeapWeek ? (int?)null : day / 28 + 1;
            DayOfMoon = IsLeapWeek ? (int?)null : day % 28 + 1;
        }

        /// <summary>Moon 1–13 (draft 7: an optional four-week label; every moon begins on a Monday); <c>null</c> in the leap week.</summary>
        public int? Moon { get; }

        /// <summary>Day of the moon, 1–28; <c>null</c> in the leap week.</summary>
        public int? DayOfMoon { get; }

        /// <summary>ISO 8601 week number, 1–53.</summary>
        public int IsoWeek { get; }

        /// <summary>ISO 8601 weekday, 1 = Monday … 7 = Sunday.</summary>
        public int IsoWeekday { get; }

        /// <summary>Quarter 1–4; <c>null</c> in the leap week, which belongs to no quarter.</summary>
        public int? QuarterNumber { get; }

        /// <summary>Week of the quarter, 1–13; <c>null</c> in the leap week.</summary>
        public int? WeekOfQuarter { get; }

        /// <summary>The English weekday name, "Monday" … "Sunday".</summary>
        public string WeekdayName => EmtWords.WeekdayNames[IsoWeekday - 1];

        /// <summary>True on days 364–370 of a long week-year.</summary>
        public bool IsLeapWeek { get; }

        public bool Equals(EmtLabels other) => IsoWeek == other.IsoWeek && IsoWeekday == other.IsoWeekday;
        public override bool Equals(object? obj) => obj is EmtLabels other && Equals(other);
        public override int GetHashCode() => IsoWeek * 8 + IsoWeekday;
        public static bool operator ==(EmtLabels left, EmtLabels right) => left.Equals(right);
        public static bool operator !=(EmtLabels left, EmtLabels right) => !left.Equals(right);

        /// <summary>The display line, "Thursday · week 50 · Q4" or "Thursday · leap week".</summary>
        public override string ToString() => IsLeapWeek
            ? WeekdayName + " · leap week"
            : WeekdayName + " · week " + IsoWeek.ToString(CultureInfo.InvariantCulture)
              + " · Q" + QuarterNumber!.Value.ToString(CultureInfo.InvariantCulture);
    }

    /// <summary>
    /// Dates in words (SPEC §3a, English): writing every official form with exactly the reference's wording, and
    /// strictly reading them back. Independent of the current culture. Other languages are a later addition and
    /// will not change these English forms.
    /// </summary>
    public static class EmtWords
    {
        private static readonly CultureInfo Inv = CultureInfo.InvariantCulture;
        private static readonly string[] Weekdays = { "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday" };
        private static readonly string[] Seasons = { "Winter", "Spring", "Summer", "Fall" };

        /// <summary>"Monday" … "Sunday"; index 0 is Monday.</summary>
        public static IReadOnlyList<string> WeekdayNames => Weekdays;

        /// <summary>The casual quarter names, index 0 = Q1: Winter, Spring, Summer, Fall. "Autumn" is also read.</summary>
        public static IReadOnlyList<string> SeasonNames => Seasons;

        /// <summary>English ordinal: 1st, 2nd, 3rd, 4th, 11th, 12th, 13th, 21st, 111th.</summary>
        /// <exception cref="ArgumentOutOfRangeException"><paramref name="n"/> is negative.</exception>
        public static string Ordinal(int n)
        {
            if (n < 0) throw new ArgumentOutOfRangeException(nameof(n), n, "An ordinal is not negative.");
            int t = n % 100;
            string suffix = t >= 10 && t <= 20 ? "th" : (n % 10) switch { 1 => "st", 2 => "nd", 3 => "rd", _ => "th" };
            return n.ToString(Inv) + suffix;
        }

        /// <summary>The 1-based display labels of a day of a week-year.</summary>
        /// <exception cref="ArgumentOutOfRangeException">The week-year is outside the supported range or the day does not exist in it.</exception>
        public static EmtLabels Labels(int weekYear, int day)
        {
            CheckDay(weekYear, day);
            return new EmtLabels(day);
        }

        /// <summary>
        /// The English written-out form of a day of a week-year, with exactly the reference's wording:
        /// "2026 day 346", "the 11th Thursday of Q4 2026", "the 11th Thursday of Fall 2026", "the 50th Thursday of 2026",
        /// "Thursday of week 50, 2026", "Thursday · week 50 · Q4". A leap-week day has no quarter: the quarter and season
        /// styles write "leap Thursday 2026", the display line "Thursday · leap week".
        /// </summary>
        /// <exception cref="ArgumentOutOfRangeException">The day does not exist, or the style is not defined.</exception>
        public static string Format(int weekYear, int day, EmtWordsStyle style = EmtWordsStyle.Quarter)
        {
            EmtLabels l = Labels(weekYear, day);
            string wd = l.WeekdayName, y = EmtInstant.FormatWeekYear(weekYear);
            switch (style)
            {
                case EmtWordsStyle.Day: return y + " day " + day.ToString("000", Inv);
                case EmtWordsStyle.Display: return l.ToString();
                case EmtWordsStyle.Quarter:
                    return l.IsLeapWeek ? "leap " + wd + " " + y
                        : "the " + Ordinal(l.WeekOfQuarter!.Value) + " " + wd + " of Q" + l.QuarterNumber!.Value.ToString(Inv) + " " + y;
                case EmtWordsStyle.Season:
                    return l.IsLeapWeek ? "leap " + wd + " " + y
                        : "the " + Ordinal(l.WeekOfQuarter!.Value) + " " + wd + " of " + Seasons[l.QuarterNumber!.Value - 1] + " " + y;
                case EmtWordsStyle.NthOfWeekYear: return "the " + Ordinal(l.IsoWeek) + " " + wd + " of " + y;
                case EmtWordsStyle.Week: return wd + " of week " + l.IsoWeek.ToString(Inv) + ", " + y;
                case EmtWordsStyle.Moon:
                    return l.IsLeapWeek ? "leap " + wd + " " + y
                        : "moon " + l.Moon!.Value.ToString(Inv) + ", day " + l.DayOfMoon!.Value.ToString(Inv) + ", " + y;
                default: throw new ArgumentOutOfRangeException(nameof(style), style, "Unknown words style.");
            }
        }

        // [0-9] (never \d), \A…\z (never $); every quantifier is bounded or anchored, so matching is linear.
        private const string YearPat = "(-?[0-9]{4,})";
        private const string WeekdayPat = "(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)";
        private const string OrdinalPat = "([1-9][0-9]?)(st|nd|rd|th)";
        private static Regex Rx(string pattern) =>
            new Regex(pattern, RegexOptions.CultureInvariant | RegexOptions.Compiled, Regex.InfiniteMatchTimeout);
        private static readonly Regex DayRx = Rx(@"\A" + YearPat + @" day ([0-9]{3})\z");
        private static readonly Regex QuarterRx = Rx(@"\Athe " + OrdinalPat + " " + WeekdayPat + " of Q([1-4]) " + YearPat + @"\z");
        private static readonly Regex SeasonRx = Rx(@"\Athe " + OrdinalPat + " " + WeekdayPat + " of (Winter|Spring|Summer|Fall|Autumn) " + YearPat + @"\z");
        private static readonly Regex YearRx = Rx(@"\Athe " + OrdinalPat + " " + WeekdayPat + " of " + YearPat + @"\z");
        private static readonly Regex WeekRx = Rx(@"\A" + WeekdayPat + @" of week ([1-9][0-9]?), " + YearPat + @"\z");
        private static readonly Regex MoonRx = Rx(@"\Amoon ([1-9][0-9]?), day ([1-9][0-9]?), " + YearPat + @"\z");
        private static readonly Regex LeapRx = Rx(@"\Aleap " + WeekdayPat + " " + YearPat + @"\z");

        /// <summary>
        /// Strictly reads a date written by <see cref="Format"/> (every style except <see cref="EmtWordsStyle.Display"/>):
        /// exact casing and single spaces, the correct ordinal suffix for the number ("11th", never "11st"), at most 13
        /// weeks in a quarter, a canonical year (no <c>-0000</c>, no leading zeros beyond four digits), and a day that
        /// exists in that week-year. "Autumn" is read as well as "Fall". Free-form natural language is not read.
        /// Week-years outside ±999 999 999 (the library's range) are rejected.
        /// </summary>
        public static bool TryParse(string? s, out int weekYear, out int day)
        {
            weekYear = 0; day = 0;
            if (s is null || s.Length > 64) return false;   // the longest valid form is under 50 characters
            int y, d;
            Match m;
            if ((m = DayRx.Match(s)).Success)
            {
                if (!TryYear(m.Groups[1].Value, out y)) return false;
                d = int.Parse(m.Groups[2].Value, NumberStyles.None, Inv);
            }
            else if ((m = QuarterRx.Match(s)).Success || (m = SeasonRx.Match(s)).Success)
            {
                if (!TryOrdinal(m, out int n) || n > 13 || !TryYear(m.Groups[5].Value, out y)) return false;
                string q = m.Groups[4].Value;
                int quarter = q.Length == 1 ? q[0] - '1' : q == "Autumn" ? 3 : Array.IndexOf(Seasons, q);
                d = quarter * 91 + (n - 1) * 7 + WeekdayIndex(m.Groups[3].Value);
            }
            else if ((m = YearRx.Match(s)).Success)
            {
                if (!TryOrdinal(m, out int n) || !TryYear(m.Groups[4].Value, out y)) return false;
                d = (n - 1) * 7 + WeekdayIndex(m.Groups[3].Value);
            }
            else if ((m = WeekRx.Match(s)).Success)
            {
                if (!TryYear(m.Groups[3].Value, out y)) return false;
                d = (int.Parse(m.Groups[2].Value, NumberStyles.None, Inv) - 1) * 7 + WeekdayIndex(m.Groups[1].Value);
            }
            else if ((m = LeapRx.Match(s)).Success)
            {
                if (!TryYear(m.Groups[2].Value, out y)) return false;
                d = 364 + WeekdayIndex(m.Groups[1].Value);
            }
            else if ((m = MoonRx.Match(s)).Success)
            {
                int moon = int.Parse(m.Groups[1].Value, NumberStyles.None, Inv), dom = int.Parse(m.Groups[2].Value, NumberStyles.None, Inv);
                if (moon > 13 || dom > 28 || !TryYear(m.Groups[3].Value, out y)) return false;   // 13 moons of 28 days
                d = (moon - 1) * 28 + dom - 1;
            }
            else return false;
            if (d >= EmtCalendar.YearLengthUnchecked(y)) return false;          // no such day in that week-year
            weekYear = y; day = d;
            return true;
        }

        /// <summary>See <see cref="TryParse(string, out int, out int)"/>.</summary>
        /// <exception cref="FormatException">Not exactly one of the written forms, or names a day that does not exist.</exception>
        public static (int WeekYear, int Day) Parse(string s)
        {
            if (s is null) throw new ArgumentNullException(nameof(s));
            if (!TryParse(s, out int weekYear, out int day))
                throw new FormatException("Not an Earth Metric Time date in words: '" + s + "'.");
            return (weekYear, day);
        }

        private static int WeekdayIndex(string name) => Array.IndexOf(Weekdays, name);

        private static bool TryOrdinal(Match m, out int n)
        {
            n = int.Parse(m.Groups[1].Value, NumberStyles.None, Inv);
            return Ordinal(n) == m.Groups[1].Value + m.Groups[2].Value;
        }

        private static bool TryYear(string s, out int year)
        {
            year = 0;
            bool negative = s[0] == '-';
            string digits = negative ? s.Substring(1) : s;
            if (digits.Length > 4 && digits[0] == '0') return false;            // non-canonical
            if (digits.Length > 9) return false;                                 // beyond the supported range
            year = int.Parse(digits, NumberStyles.None, Inv);
            if (negative && year == 0) return false;                             // -0000
            if (negative) year = -year;
            return true;
        }

        internal static void CheckDay(int weekYear, int day)
        {
            EmtCalendar.CheckWeekYear(weekYear, nameof(weekYear));
            if (day < 0 || day >= EmtCalendar.YearLengthUnchecked(weekYear))
                throw new ArgumentOutOfRangeException(nameof(day), day, "Day out of range for that week-year.");
        }
    }
}
