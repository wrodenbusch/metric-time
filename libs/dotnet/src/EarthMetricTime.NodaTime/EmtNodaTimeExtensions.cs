using System;
using NodaTime;

namespace EarthMetricTime.NodaTime
{
    /// <summary>
    /// NodaTime adapters. NodaTime instants have nanosecond resolution, so conversions are exact in both
    /// directions inside NodaTime's range (Gregorian years −9998 … 9999); outside it they throw
    /// <see cref="OverflowException"/>. Every conversion goes through the instant.
    /// </summary>
    public static class EmtNodaTimeExtensions
    {
        private static readonly EmtInstant Min = Instant.MinValue.ToEmt();
        private static readonly EmtInstant Max = Instant.MaxValue.ToEmt();

        public static EmtInstant ToEmt(this Instant instant)
        {
            // Through exact integer nanoseconds; EmtInstant does the floor division itself.
            return EmtInstant.FromUnixNanoseconds((instant - NodaConstants.UnixEpoch).ToBigIntegerNanoseconds());
        }

        public static EmtInstant ToEmt(this ZonedDateTime value) => value.ToInstant().ToEmt();

        public static EmtInstant ToEmt(this OffsetDateTime value) => value.ToInstant().ToEmt();

        /// <summary>00:00 UTC of a calendar day: the <see cref="LocalDate"/> is read as a UTC day.</summary>
        public static EmtInstant ToEmtAtStartOfUtcDay(this LocalDate date) =>
            date.AtMidnight().InUtc().ToInstant().ToEmt();

        /// <exception cref="OverflowException">Outside NodaTime's range.</exception>
        public static Instant ToInstant(this EmtInstant value)
        {
            if (value < Min || value > Max)
                throw new OverflowException("The instant " + value.ToStamp() + " is outside the range of NodaTime.");
            return NodaConstants.UnixEpoch + Duration.FromNanoseconds(value.UnixNanoseconds);
        }

        public static ZonedDateTime ToZonedDateTimeUtc(this EmtInstant value) => value.ToInstant().InUtc();

        /// <summary>The ISO calendar day (UTC) containing the instant.</summary>
        public static LocalDate ToUtcLocalDate(this EmtInstant value) => value.ToInstant().InUtc().Date;

        /// <summary>Exact while the duration fits NodaTime's range.</summary>
        public static EmtDuration ToEmtDuration(this Duration value) =>
            EmtDuration.FromNanoseconds(value.ToBigIntegerNanoseconds());

        public static Duration ToNodaDuration(this EmtDuration value) => Duration.FromNanoseconds(value.Nanoseconds);
    }
}
