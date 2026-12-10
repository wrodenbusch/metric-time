// What "set the clock to this EMT reading" means, as pure data. No Windows API here, so this
// file is compiled and tested on Linux too; Program.cs hands the result to SetSystemTime.

using System;
using System.Globalization;
using System.Numerics;

namespace EmtTray
{
    internal sealed class ClockPlan
    {
        public BigInteger UnixNs { get; private set; }
        public DateTimeOffset Utc { get; private set; }     // floored to the millisecond, the resolution of SYSTEMTIME
        public string Stamp { get; private set; } = "";

        // The fields handed to SetSystemTime (always UTC).
        public ushort GregorianYear => (ushort)Utc.Year;    // for the Windows API; this is NOT the EMT week-year
        public ushort Month => (ushort)Utc.Month;
        public ushort DayOfWeek => (ushort)Utc.DayOfWeek;   // Windows: 0 = Sunday
        public ushort DayOfMonth => (ushort)Utc.Day;
        public ushort Hour => (ushort)Utc.Hour;
        public ushort Minute => (ushort)Utc.Minute;
        public ushort Second => (ushort)Utc.Second;
        public ushort Milliseconds => (ushort)Utc.Millisecond;

        /// <summary>
        /// <paramref name="text"/> is a stamp ("2026@346.534"), restricted form, day count ("mjd61384.534"),
        /// or a time alone ("534emt"), which means that time on the UTC day containing <paramref name="now"/>.
        /// Throws FormatException for anything else and ArgumentOutOfRangeException for an instant
        /// Windows cannot hold (SYSTEMTIME: years 1601-30827; DateTimeOffset caps this at 9999).
        /// </summary>
        public static ClockPlan Resolve(string text, DateTimeOffset now)
        {
            BigInteger ns;
            if (EmtCore.IsTime(text))
            {
                BigInteger day = EmtCore.FloorDiv(EmtCore.ToUnixNs(now), EmtCore.NsPerDay);
                ns = day * EmtCore.NsPerDay + EmtCore.ParseTime(text);
            }
            else
            {
                ns = EmtCore.Parse(text);
            }
            DateTimeOffset utc = EmtCore.ToDateTimeOffset(EmtCore.FloorDiv(ns, 1_000_000) * 1_000_000);
            if (utc.Year < 1601) throw new ArgumentOutOfRangeException(nameof(text), "Windows cannot set a clock before 1601");
            return new ClockPlan { UnixNs = ns, Utc = utc, Stamp = EmtCore.FormatStamp(ns, 5) };
        }

        /// <summary>Exactly what would be set; printed by --dry-run and shown before the UAC prompt.</summary>
        public string Describe()
        {
            return string.Format(CultureInfo.InvariantCulture,
                "system clock <- {0} = {1:yyyy-MM-dd'T'HH:mm:ss.fff}Z (SetSystemTime wYear={2} wMonth={3} wDayOfWeek={4} wDay={5} wHour={6} wMinute={7} wSecond={8} wMilliseconds={9})",
                Stamp, Utc.UtcDateTime, GregorianYear, Month, DayOfWeek, DayOfMonth, Hour, Minute, Second, Milliseconds);
        }
    }
}
