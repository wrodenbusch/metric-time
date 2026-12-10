using System;
using System.Numerics;

namespace EarthMetricTime
{
    /// <summary>What <see cref="EmtInstant.PlusYears(int, YearOverflow)"/> does when a leap-week day
    /// (364–370) lands in a short week-year.</summary>
    public enum YearOverflow
    {
        /// <summary>Clamp to day 363, the last day of the short year (the default).</summary>
        Clamp = 0,
        /// <summary>Throw <see cref="ArgumentOutOfRangeException"/>.</summary>
        Throw = 1,
    }

    /// <summary>Calendar arithmetic of Earth Metric Time. Every division is a floor division.</summary>
    public static class EmtCalendar
    {
        /// <summary>Nanoseconds in a day: every EMT day is exactly 86 400 SI seconds.</summary>
        public const long NanosecondsPerDay = 86_400_000_000_000L;

        /// <summary>The Modified Julian Date of 1970-01-01.</summary>
        public const long MjdOfUnixEpoch = 40_587;

        /// <summary>The largest number of fraction digits a formatter or parser accepts.</summary>
        public const int MaxFractionDigits = 18;

        /// <summary>Smallest week-year this library supports.</summary>
        public const int MinWeekYear = -999_999_999;

        /// <summary>Largest week-year this library supports.</summary>
        public const int MaxWeekYear = 999_999_999;

        internal static readonly long MinUnixDay = YearStartUnchecked(MinWeekYear);
        internal static readonly long MaxUnixDay = YearStartUnchecked((long)MaxWeekYear + 1) - 1;

        internal static long FloorDiv(long a, long b)
        {
            long q = a / b;
            if (a % b != 0 && (a < 0) != (b < 0)) q--;
            return q;
        }

        internal static long FloorMod(long a, long b)
        {
            long r = a % b;
            if (r != 0 && (r < 0) != (b < 0)) r += b;
            return r;
        }

        internal static BigInteger FloorDiv(BigInteger a, BigInteger b, out BigInteger remainder)
        {
            BigInteger q = BigInteger.DivRem(a, b, out remainder);
            if (remainder.Sign != 0 && (remainder.Sign < 0) != (b.Sign < 0))
            {
                q -= BigInteger.One;
                remainder += b;
            }
            return q;
        }

        /// <summary>Days since 1970-01-01 of a proleptic Gregorian date.</summary>
        internal static long DaysFromCivil(long y, int m, int d)
        {
            if (m <= 2) y -= 1;
            long era = FloorDiv(y, 400);
            long yoe = y - era * 400;                                   // 0..399
            long doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1;  // non-negative
            long doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;           // non-negative
            return era * 146097 + doe - 719468;
        }

        /// <summary>Proleptic Gregorian year containing a Unix day.</summary>
        internal static long CivilYear(long unixDay)
        {
            long z = unixDay + 719468;
            long era = FloorDiv(z, 146097);
            long doe = z - era * 146097;                                 // 0..146096
            long yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
            long doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
            long mp = (5 * doy + 2) / 153;
            long m = mp + (mp < 10 ? 3 : -9);
            return yoe + era * 400 + (m <= 2 ? 1 : 0);
        }

        /// <summary>Weekday of a Unix day (days since 1970-01-01): 0 = Monday … 6 = Sunday.</summary>
        public static int WeekdayOfUnixDay(long unixDay) => (int)FloorMod(unixDay + 3, 7);

        internal static long YearStartUnchecked(long weekYear)
        {
            long jan4 = DaysFromCivil(weekYear, 1, 4);
            return jan4 - FloorMod(jan4 + 3, 7);
        }

        internal static int YearLengthUnchecked(long weekYear) =>
            (int)(YearStartUnchecked(weekYear + 1) - YearStartUnchecked(weekYear));

        internal static void CheckWeekYear(int weekYear, string paramName)
        {
            if (weekYear < MinWeekYear || weekYear > MaxWeekYear)
                throw new ArgumentOutOfRangeException(paramName, weekYear, "Week-year out of the supported range.");
        }

        /// <summary>Unix day (days since 1970-01-01) of day 0 of a week-year: the Monday of the week
        /// containing 4 January of that Gregorian year.</summary>
        public static long YearStartUnixDay(int weekYear)
        {
            CheckWeekYear(weekYear, nameof(weekYear));
            return YearStartUnchecked(weekYear);
        }

        /// <summary>Number of days in a week-year: 364 or 371.</summary>
        public static int YearLength(int weekYear)
        {
            CheckWeekYear(weekYear, nameof(weekYear));
            return YearLengthUnchecked(weekYear);
        }

        internal static void CheckNthOfQuarter(int n, int isoWeekday)
        {
            if (n == 0 || n < -13 || n > 13)
                throw new ArgumentOutOfRangeException(nameof(n), n, "n must be 1 to 13, or -1 to -13 counting from the end.");
            if (isoWeekday < 1 || isoWeekday > 7)
                throw new ArgumentOutOfRangeException(nameof(isoWeekday), isoWeekday, "The ISO weekday is 1 (Monday) to 7 (Sunday).");
        }

        internal static int NthWeekdayOfQuarterUnchecked(int quarterNumber, int n, int isoWeekday) =>
            (quarterNumber - 1) * 91 + (n > 0 ? n - 1 : 13 + n) * 7 + isoWeekday - 1;

        /// <summary>
        /// Day number (0-based) of the <paramref name="n"/>th <paramref name="isoWeekday"/> of a quarter (SPEC §3a):
        /// <paramref name="n"/> is 1…13, or −1…−13 counting from the end ("the last Friday" is n = −1, the 13th);
        /// <paramref name="quarterNumber"/> is 1–4; <paramref name="isoWeekday"/> is 1 = Monday … 7 = Sunday.
        /// Quarters are 13 whole weeks, so the answer is the same in every week-year: the third Monday of Q1 is day 014.
        /// </summary>
        /// <exception cref="ArgumentOutOfRangeException">Any argument out of range.</exception>
        public static int NthWeekdayOfQuarter(int weekYear, int quarterNumber, int n, int isoWeekday)
        {
            CheckWeekYear(weekYear, nameof(weekYear));
            if (quarterNumber < 1 || quarterNumber > 4)
                throw new ArgumentOutOfRangeException(nameof(quarterNumber), quarterNumber, "The quarter number is 1 to 4.");
            CheckNthOfQuarter(n, isoWeekday);
            return NthWeekdayOfQuarterUnchecked(quarterNumber, n, isoWeekday);
        }

        /// <summary>
        /// Day number (0-based) of the <paramref name="n"/>th <paramref name="isoWeekday"/> of a week-year:
        /// <paramref name="n"/> is 1…52 (53 in a long year; it equals the ISO week), or negative counting from the end.
        /// </summary>
        /// <exception cref="ArgumentOutOfRangeException">Any argument out of range.</exception>
        public static int NthWeekdayOfYear(int weekYear, int n, int isoWeekday)
        {
            int weeks = YearLength(weekYear) / 7;
            if (n == 0 || n < -weeks || n > weeks)
                throw new ArgumentOutOfRangeException(nameof(n), n, "n must be 1 to the number of weeks in the year, or negative from the end.");
            if (isoWeekday < 1 || isoWeekday > 7)
                throw new ArgumentOutOfRangeException(nameof(isoWeekday), isoWeekday, "The ISO weekday is 1 (Monday) to 7 (Sunday).");
            return (n > 0 ? n - 1 : weeks + n) * 7 + isoWeekday - 1;
        }

        /// <summary>True when the week-year has a leap week (371 days).</summary>
        public static bool IsLongYear(int weekYear) => YearLength(weekYear) == 371;
    }
}
