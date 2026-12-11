using System;
using System.Numerics;
using System.Text.Json.Serialization;

namespace EarthMetricTime
{
    /// <summary>
    /// An instant on the Earth Metric Time scale: one clock and one date for the whole Earth.
    /// Stored as a whole Unix day plus nanoseconds of that day, so it holds every nanosecond of
    /// week-years −999 999 999 … 999 999 999 exactly (far beyond <see cref="DateTimeOffset"/>).
    /// <c>default(EmtInstant)</c> is the Unix epoch, <c>1970@003.00000</c>.
    /// </summary>
    /// <remarks>
    /// There is deliberately no <c>Year</c> property: the year number is the ISO 8601 week-numbering
    /// year, exposed as <see cref="WeekYear"/>, and differs from the Gregorian year around most New Years.
    /// </remarks>
    [JsonConverter(typeof(EmtInstantJsonConverter))]
    public readonly partial struct EmtInstant : IEquatable<EmtInstant>, IComparable<EmtInstant>, IComparable, IFormattable
#if NET8_0_OR_GREATER
        , ISpanFormattable, IParsable<EmtInstant>
#endif
    {
        private const long D = EmtCalendar.NanosecondsPerDay;
        private static readonly BigInteger BigD = new BigInteger(D);

        private readonly long _unixDay;
        private readonly long _nsOfDay;

        private EmtInstant(long unixDay, long nsOfDay)
        {
            _unixDay = unixDay;
            _nsOfDay = nsOfDay;
        }

        /// <summary>The Unix epoch, 1970-01-01T00:00:00Z = <c>1970@003</c>.</summary>
        public static EmtInstant UnixEpoch => default;

        /// <summary>The earliest supported instant (day 0 of week-year −999 999 999).</summary>
        public static EmtInstant MinValue => new EmtInstant(EmtCalendar.MinUnixDay, 0);

        /// <summary>The latest supported instant (last nanosecond of week-year 999 999 999).</summary>
        public static EmtInstant MaxValue => new EmtInstant(EmtCalendar.MaxUnixDay, D - 1);

        // ------------------------------------------------------------------ construction

        private static bool DayInRange(long unixDay) =>
            unixDay >= EmtCalendar.MinUnixDay && unixDay <= EmtCalendar.MaxUnixDay;

        /// <summary>From a Unix day (days since 1970-01-01, may be negative) and nanoseconds of that day.</summary>
        public static EmtInstant FromUnixDay(long unixDay, long nanosecondOfDay = 0)
        {
            if (!DayInRange(unixDay))
                throw new ArgumentOutOfRangeException(nameof(unixDay), unixDay, "Day out of the supported range.");
            if (nanosecondOfDay < 0 || nanosecondOfDay >= D)
                throw new ArgumentOutOfRangeException(nameof(nanosecondOfDay), nanosecondOfDay, "Time of day out of range.");
            return new EmtInstant(unixDay, nanosecondOfDay);
        }

        /// <summary>From EMT fields. <paramref name="day"/> counts from 0 and must exist in that week-year.</summary>
        public static EmtInstant FromFields(int weekYear, int day, long nanosecondOfDay = 0)
        {
            EmtCalendar.CheckWeekYear(weekYear, nameof(weekYear));
            if (day < 0 || day >= EmtCalendar.YearLengthUnchecked(weekYear))
                throw new ArgumentOutOfRangeException(nameof(day), day, "Day out of range for that week-year.");
            if (nanosecondOfDay < 0 || nanosecondOfDay >= D)
                throw new ArgumentOutOfRangeException(nameof(nanosecondOfDay), nanosecondOfDay, "Time of day out of range.");
            return new EmtInstant(EmtCalendar.YearStartUnchecked(weekYear) + day, nanosecondOfDay);
        }

        /// <summary>From a Modified Julian Date day number and nanoseconds of that day.</summary>
        public static EmtInstant FromMjdDay(long mjdDay, long nanosecondOfDay = 0) =>
            FromUnixDay(checked(mjdDay - EmtCalendar.MjdOfUnixEpoch), nanosecondOfDay);

        /// <summary>From nanoseconds since the Unix epoch (64-bit: about years 1678–2262).</summary>
        public static EmtInstant FromUnixNanoseconds(long unixNanoseconds) =>
            new EmtInstant(EmtCalendar.FloorDiv(unixNanoseconds, D), EmtCalendar.FloorMod(unixNanoseconds, D));

        /// <summary>From nanoseconds since the Unix epoch, any magnitude within the supported range.</summary>
        public static EmtInstant FromUnixNanoseconds(BigInteger unixNanoseconds)
        {
            if (!TryFromUnixNanoseconds(unixNanoseconds, out EmtInstant result))
                throw new ArgumentOutOfRangeException(nameof(unixNanoseconds), "Instant out of the supported range.");
            return result;
        }

        internal static bool TryFromUnixNanoseconds(BigInteger unixNanoseconds, out EmtInstant result)
        {
            BigInteger day = EmtCalendar.FloorDiv(unixNanoseconds, BigD, out BigInteger rem);
            if (day < EmtCalendar.MinUnixDay || day > EmtCalendar.MaxUnixDay)
            {
                result = default;
                return false;
            }
            result = new EmtInstant((long)day, (long)rem);
            return true;
        }

        /// <summary>From milliseconds since the Unix epoch.</summary>
        public static EmtInstant FromUnixMilliseconds(long unixMilliseconds) =>
            FromUnixDay(EmtCalendar.FloorDiv(unixMilliseconds, 86_400_000L),
                        EmtCalendar.FloorMod(unixMilliseconds, 86_400_000L) * 1_000_000L);

        /// <summary>From seconds since the Unix epoch.</summary>
        public static EmtInstant FromUnixSeconds(long unixSeconds) =>
            FromUnixDay(EmtCalendar.FloorDiv(unixSeconds, 86_400L),
                        EmtCalendar.FloorMod(unixSeconds, 86_400L) * 1_000_000_000L);

        // ------------------------------------------------------------------ fields

        /// <summary>Days since 1970-01-01 (floor; negative before the epoch).</summary>
        public long UnixDay => _unixDay;

        /// <summary>Nanoseconds since 00:00 UTC of the day, 0 ≤ value &lt; 86.4e12.</summary>
        public long NanosecondOfDay => _nsOfDay;

        /// <summary>The ISO 8601 week-numbering year. NOT the Gregorian year: 1 January 2027 is <c>2026@368</c>.</summary>
        public int WeekYear => (int)EmtCalendar.CivilYear(_unixDay - Weekday + 3);

        /// <summary>Day of the week-year, counting from 0 (0–363, or 0–370 in a long year).</summary>
        public int Day => (int)(_unixDay - EmtCalendar.YearStartUnchecked(WeekYear));

        /// <summary>0 = Monday … 6 = Sunday, for arithmetic. Displays use <see cref="WeekdayName"/> or <see cref="IsoWeekday"/>.</summary>
        public int Weekday => EmtCalendar.WeekdayOfUnixDay(_unixDay);

        /// <summary>ISO 8601 weekday, 1 = Monday … 7 = Sunday.</summary>
        public int IsoWeekday => Weekday + 1;

        /// <summary>Week of the week-year counting from 0 (0–51, or 0–52 in a long year), for arithmetic. Displays use <see cref="IsoWeek"/>.</summary>
        public int Week => Day / 7;

        /// <summary>ISO 8601 week number, 1–53.</summary>
        public int IsoWeek => Week + 1;

        /// <summary>Quarter 0–3 for arithmetic; the value 4 means the leap week (days 364–370), which belongs to no quarter. Displays use <see cref="QuarterNumber"/>.</summary>
        public int Quarter => Day / 91;

        /// <summary>True on days 364–370 of a long year.</summary>
        public bool IsLeapWeek => Day >= 364;

        /// <summary>Quarter label 1–4 (SPEC §3a); <c>null</c> in the leap week. For arithmetic use the 0-based <see cref="Quarter"/>.</summary>
        public int? QuarterNumber => Labels.QuarterNumber;

        /// <summary>Week of the quarter, 1–13 (SPEC §3a); <c>null</c> in the leap week.</summary>
        public int? WeekOfQuarter => Labels.WeekOfQuarter;

        /// <summary>Moon 1–13 (draft 7, an optional four-week label); <c>null</c> in the leap week.</summary>
        public int? Moon => Labels.Moon;

        /// <summary>Day of the moon, 1–28; <c>null</c> in the leap week.</summary>
        public int? DayOfMoon => Labels.DayOfMoon;

        /// <summary>The English weekday name, "Monday" … "Sunday".</summary>
        public string WeekdayName => EmtWords.WeekdayNames[Weekday];

        /// <summary>All 1-based display labels of this day (SPEC §3a).</summary>
        public EmtLabels Labels => new EmtLabels(Day);

        /// <summary>True when the week-year has 371 days.</summary>
        public bool IsLongYear => EmtCalendar.YearLengthUnchecked(WeekYear) == 371;

        /// <summary>The Modified Julian Date day number (<c>UnixDay + 40587</c>).</summary>
        public long MjdDay => _unixDay + EmtCalendar.MjdOfUnixEpoch;

        /// <summary>Whole millidays elapsed today, 0–999 (truncated).</summary>
        public int Milliday => (int)(_nsOfDay / 86_400_000_000L);

        /// <summary>The week-year, day and time of day in one call.</summary>
        public void Deconstruct(out int weekYear, out int day, out long nanosecondOfDay)
        {
            weekYear = WeekYear;
            day = (int)(_unixDay - EmtCalendar.YearStartUnchecked(weekYear));
            nanosecondOfDay = _nsOfDay;
        }

        /// <summary>Nanoseconds since the Unix epoch, exact.</summary>
        public BigInteger UnixNanoseconds => new BigInteger(_unixDay) * BigD + _nsOfDay;

        /// <summary>Nanoseconds since the Unix epoch as a 64-bit integer.</summary>
        /// <exception cref="OverflowException">Outside about years 1678–2262.</exception>
        public long ToUnixNanosecondsInt64() => checked((long)UnixNanoseconds);

        /// <summary>Milliseconds since the Unix epoch, truncated toward minus infinity.</summary>
        public long ToUnixMilliseconds() => checked(_unixDay * 86_400_000L + _nsOfDay / 1_000_000L);

        /// <summary>Seconds since the Unix epoch, truncated toward minus infinity.</summary>
        public long ToUnixSeconds() => checked(_unixDay * 86_400L + _nsOfDay / 1_000_000_000L);

        // ------------------------------------------------------------------ arithmetic

        /// <summary>The result of arithmetic: <see cref="OverflowException"/> outside the supported range.</summary>
        private static EmtInstant Arith(long unixDay, long nsOfDay)
        {
            if (!DayInRange(unixDay)) throw RangeOverflow();
            return new EmtInstant(unixDay, nsOfDay);
        }

        private static OverflowException RangeOverflow() =>
            new OverflowException("The result is outside the supported range (week-years -999 999 999 to 999 999 999).");

        private static long AddDays(long unixDay, long days)
        {
            try { return checked(unixDay + days); }
            catch (OverflowException) { throw RangeOverflow(); }
        }

        // Every arithmetic method below throws OverflowException, and only that, when the result would leave the
        // supported range; arguments that are invalid in themselves throw ArgumentOutOfRangeException.

        /// <summary>Plain addition of whole days.</summary>
        /// <exception cref="OverflowException">The result is outside the supported range.</exception>
        public EmtInstant PlusDays(long days) => Arith(AddDays(_unixDay, days), _nsOfDay);

        /// <summary>Plain addition of whole weeks.</summary>
        /// <exception cref="OverflowException">The result is outside the supported range.</exception>
        public EmtInstant PlusWeeks(long weeks) =>
            weeks > long.MaxValue / 7 || weeks < long.MinValue / 7 ? throw RangeOverflow() : PlusDays(weeks * 7);

        /// <summary>Plain addition of nanoseconds.</summary>
        /// <exception cref="OverflowException">The result is outside the supported range.</exception>
        public EmtInstant PlusNanoseconds(long nanoseconds)
        {
            long days = EmtCalendar.FloorDiv(nanoseconds, D);
            long ns = _nsOfDay + EmtCalendar.FloorMod(nanoseconds, D);
            if (ns >= D) { ns -= D; days++; }
            return Arith(AddDays(_unixDay, days), ns);
        }

        /// <summary>Adds a duration.</summary>
        /// <exception cref="OverflowException">The result is outside the supported range.</exception>
        public EmtInstant Plus(EmtDuration duration) =>
            TryFromUnixNanoseconds(UnixNanoseconds + duration.Nanoseconds, out EmtInstant r) ? r : throw RangeOverflow();

        /// <summary>Subtracts a duration.</summary>
        /// <exception cref="OverflowException">The result is outside the supported range.</exception>
        public EmtInstant Minus(EmtDuration duration) =>
            TryFromUnixNanoseconds(UnixNanoseconds - duration.Nanoseconds, out EmtInstant r) ? r : throw RangeOverflow();

        /// <summary>Adds a <see cref="TimeSpan"/> (100 ns ticks, exact).</summary>
        /// <exception cref="OverflowException">The result is outside the supported range.</exception>
        public EmtInstant Plus(TimeSpan timeSpan)
        {
            const long ticksPerDay = 864_000_000_000L;
            long days = EmtCalendar.FloorDiv(timeSpan.Ticks, ticksPerDay);
            long ns = _nsOfDay + EmtCalendar.FloorMod(timeSpan.Ticks, ticksPerDay) * 100L;
            if (ns >= D) { ns -= D; days++; }
            return Arith(AddDays(_unixDay, days), ns);
        }

        /// <summary>Subtracts a <see cref="TimeSpan"/>.</summary>
        /// <exception cref="OverflowException">The result is outside the supported range.</exception>
        public EmtInstant Minus(TimeSpan timeSpan) => Minus(EmtDuration.FromTimeSpan(timeSpan));

        /// <summary>The exact duration from <paramref name="other"/> to this instant.</summary>
        public EmtDuration Minus(EmtInstant other) =>
            EmtDuration.FromNanoseconds(new BigInteger(_unixDay - other._unixDay) * BigD + (_nsOfDay - other._nsOfDay));

        /// <summary>
        /// The same day number and time of day <paramref name="years"/> week-years on. A leap-week day
        /// (364–370) landing in a short year clamps to day 363, or throws with <see cref="YearOverflow.Throw"/>.
        /// </summary>
        /// <exception cref="OverflowException">The resulting week-year is outside the supported range.</exception>
        /// <exception cref="ArgumentOutOfRangeException">With <see cref="YearOverflow.Throw"/>, the day does not exist in
        /// the target week-year; or <paramref name="overflow"/> is not a defined value.</exception>
        public EmtInstant PlusYears(int years, YearOverflow overflow = YearOverflow.Clamp)
        {
            if (overflow != YearOverflow.Clamp && overflow != YearOverflow.Throw)
                throw new ArgumentOutOfRangeException(nameof(overflow), overflow, "Unknown YearOverflow value.");
            int wy = WeekYear;
            long target = (long)wy + years;
            if (target < EmtCalendar.MinWeekYear || target > EmtCalendar.MaxWeekYear)
                throw RangeOverflow();
            long day = _unixDay - EmtCalendar.YearStartUnchecked(wy);
            if (day >= EmtCalendar.YearLengthUnchecked(target))
            {
                if (overflow != YearOverflow.Clamp)
                    throw new ArgumentOutOfRangeException(nameof(years), years,
                        "Day " + day.ToString(System.Globalization.CultureInfo.InvariantCulture) + " does not exist in the target week-year.");
                day = 363;
            }
            return new EmtInstant(EmtCalendar.YearStartUnchecked(target) + day, _nsOfDay);
        }

        /// <summary>
        /// 00:00 UTC of the next day that is the <paramref name="n"/>th <paramref name="isoWeekday"/> of a quarter,
        /// strictly after this instant: <c>NextQuarterly(3, 1)</c> is the next "third Monday of the quarter", which falls
        /// on days 014, 105, 196 and 287 of every week-year. <paramref name="n"/> is 1…13, or −1…−13 counting from the
        /// end of the quarter; <paramref name="isoWeekday"/> is 1 = Monday … 7 = Sunday.
        /// </summary>
        /// <exception cref="ArgumentOutOfRangeException">n or the weekday is out of range.</exception>
        /// <exception cref="OverflowException">The next occurrence is beyond the supported range.</exception>
        public EmtInstant NextQuarterly(int n, int isoWeekday)
        {
            EmtCalendar.CheckNthOfQuarter(n, isoWeekday);
            int wy = WeekYear;
            for (long yy = wy; yy <= (long)wy + 1; yy++)
            {
                if (yy > EmtCalendar.MaxWeekYear) break;
                for (int q = 1; q <= 4; q++)
                {
                    var t = new EmtInstant(EmtCalendar.YearStartUnchecked(yy) + EmtCalendar.NthWeekdayOfQuarterUnchecked(q, n, isoWeekday), 0);
                    if (t > this) return t;
                }
            }
            throw RangeOverflow();
        }

        /// <summary>00:00 UTC of this day.</summary>
        public EmtInstant StartOfDay => new EmtInstant(_unixDay, 0);

        public static EmtInstant operator +(EmtInstant instant, EmtDuration duration) => instant.Plus(duration);
        public static EmtInstant operator -(EmtInstant instant, EmtDuration duration) => instant.Minus(duration);
        public static EmtInstant operator +(EmtInstant instant, TimeSpan timeSpan) => instant.Plus(timeSpan);
        public static EmtInstant operator -(EmtInstant instant, TimeSpan timeSpan) => instant.Minus(timeSpan);
        public static EmtDuration operator -(EmtInstant left, EmtInstant right) => left.Minus(right);

        // ------------------------------------------------------------------ equality and order

        public bool Equals(EmtInstant other) => _unixDay == other._unixDay && _nsOfDay == other._nsOfDay;
        public override bool Equals(object? obj) => obj is EmtInstant other && Equals(other);
        public override int GetHashCode() => unchecked(_unixDay.GetHashCode() * 397 ^ _nsOfDay.GetHashCode());

        public int CompareTo(EmtInstant other)
        {
            int c = _unixDay.CompareTo(other._unixDay);
            return c != 0 ? c : _nsOfDay.CompareTo(other._nsOfDay);
        }

        int IComparable.CompareTo(object? obj)
        {
            if (obj is null) return 1;
            if (obj is EmtInstant other) return CompareTo(other);
            throw new ArgumentException("Object must be an EmtInstant.", nameof(obj));
        }

        public static bool operator ==(EmtInstant left, EmtInstant right) => left.Equals(right);
        public static bool operator !=(EmtInstant left, EmtInstant right) => !left.Equals(right);
        public static bool operator <(EmtInstant left, EmtInstant right) => left.CompareTo(right) < 0;
        public static bool operator >(EmtInstant left, EmtInstant right) => left.CompareTo(right) > 0;
        public static bool operator <=(EmtInstant left, EmtInstant right) => left.CompareTo(right) <= 0;
        public static bool operator >=(EmtInstant left, EmtInstant right) => left.CompareTo(right) >= 0;
    }
}
