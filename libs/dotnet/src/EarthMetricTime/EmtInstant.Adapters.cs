using System;

namespace EarthMetricTime
{
    // Adapters to the BCL date/time types. Every conversion goes through the instant; none copies a year number.
    // BCL instants are 100 ns ticks and cover Gregorian years 0001–9999 only: conversions TO a BCL type truncate
    // toward minus infinity to the tick and throw OverflowException outside that range.
    public readonly partial struct EmtInstant
    {
        private const long TicksPerDay = 864_000_000_000L;
        private const long UnixEpochTicks = 621_355_968_000_000_000L;   // DateTime ticks of 1970-01-01T00:00:00Z
        private const long MaxDateTimeTicks = 3_155_378_975_999_999_999L;

        /// <summary>The current instant, read from <see cref="DateTimeOffset.UtcNow"/>.</summary>
        public static EmtInstant Now => FromDateTimeOffset(DateTimeOffset.UtcNow);

#if NET8_0_OR_GREATER
        /// <summary>The current instant according to a <see cref="TimeProvider"/> (for testable clocks).</summary>
        public static EmtInstant GetNow(TimeProvider timeProvider)
        {
            ArgumentNullException.ThrowIfNull(timeProvider);
            return FromDateTimeOffset(timeProvider.GetUtcNow());
        }
#endif

        private static EmtInstant FromUtcTicks(long utcTicks)
        {
            long t = utcTicks - UnixEpochTicks;
            return new EmtInstant(EmtCalendar.FloorDiv(t, TicksPerDay), EmtCalendar.FloorMod(t, TicksPerDay) * 100L);
        }

        private bool TryGetUtcTicks(out long utcTicks)
        {
            utcTicks = 0;
            if (_unixDay < -800_000L || _unixDay > 3_000_000L) return false;   // generous pre-check, no overflow below
            long t = _unixDay * TicksPerDay + _nsOfDay / 100L + UnixEpochTicks;
            if (t < 0 || t > MaxDateTimeTicks) return false;
            utcTicks = t;
            return true;
        }

        private long UtcTicksOrThrow()
        {
            if (!TryGetUtcTicks(out long t))
                throw new OverflowException("The instant " + ToStamp() + " is outside the range of the .NET date types (years 0001-9999).");
            return t;
        }

        /// <summary>From a <see cref="DateTimeOffset"/>. Exact; the offset is discarded (EMT has no zones).</summary>
        public static EmtInstant FromDateTimeOffset(DateTimeOffset value) => FromUtcTicks(value.UtcTicks);

        /// <summary>To a <see cref="DateTimeOffset"/> with offset zero, truncated toward minus infinity to the 100 ns tick.</summary>
        /// <exception cref="OverflowException">Outside Gregorian years 0001–9999.</exception>
        public DateTimeOffset ToDateTimeOffset() => new DateTimeOffset(UtcTicksOrThrow(), TimeSpan.Zero);

        /// <summary>Non-throwing <see cref="ToDateTimeOffset"/>.</summary>
        public bool TryToDateTimeOffset(out DateTimeOffset value)
        {
            if (TryGetUtcTicks(out long t)) { value = new DateTimeOffset(t, TimeSpan.Zero); return true; }
            value = default;
            return false;
        }

        /// <summary>
        /// From a <see cref="DateTime"/>. <see cref="DateTimeKind.Utc"/> is taken as is; <see cref="DateTimeKind.Local"/>
        /// is converted with <see cref="DateTime.ToUniversalTime"/>; <see cref="DateTimeKind.Unspecified"/> is REJECTED,
        /// because guessing a zone would silently shift the instant. Use <see cref="FromDateTimeAssumingUtc"/> or
        /// <see cref="DateTime.SpecifyKind"/> to state what an unspecified value means.
        /// </summary>
        /// <exception cref="ArgumentException">The value's <see cref="DateTime.Kind"/> is Unspecified.</exception>
        public static EmtInstant FromDateTime(DateTime value)
        {
            switch (value.Kind)
            {
                case DateTimeKind.Utc: return FromUtcTicks(value.Ticks);
                case DateTimeKind.Local: return FromUtcTicks(value.ToUniversalTime().Ticks);
                default:
                    throw new ArgumentException(
                        "DateTime.Kind is Unspecified: EMT needs an instant. Use FromDateTimeAssumingUtc or DateTime.SpecifyKind.",
                        nameof(value));
            }
        }

        /// <summary>From a <see cref="DateTime"/> whose clock reading is UTC whatever its <see cref="DateTime.Kind"/> says.</summary>
        public static EmtInstant FromDateTimeAssumingUtc(DateTime value) => FromUtcTicks(value.Ticks);

        /// <summary>To a <see cref="DateTime"/> of kind <see cref="DateTimeKind.Utc"/>, truncated to the tick.</summary>
        /// <exception cref="OverflowException">Outside Gregorian years 0001–9999.</exception>
        public DateTime ToDateTimeUtc() => new DateTime(UtcTicksOrThrow(), DateTimeKind.Utc);

        /// <summary>The time elapsed since 00:00 UTC as a <see cref="TimeSpan"/>, truncated to the tick.</summary>
        public TimeSpan TimeOfDay => new TimeSpan(_nsOfDay / 100L);

#if NET8_0_OR_GREATER
        /// <summary>00:00 UTC of a Gregorian calendar day (the <see cref="DateOnly"/> is read as a UTC day).</summary>
        public static EmtInstant FromDateOnly(DateOnly date) =>
            new EmtInstant(date.DayNumber - 719_162L, 0);               // DayNumber of 1970-01-01 is 719162

        /// <summary>A UTC day and UTC time of day.</summary>
        public static EmtInstant FromDateOnly(DateOnly date, TimeOnly utcTime) =>
            new EmtInstant(date.DayNumber - 719_162L, utcTime.Ticks * 100L);

        /// <summary>The Gregorian calendar day (UTC) containing this instant.</summary>
        /// <exception cref="OverflowException">Outside Gregorian years 0001–9999.</exception>
        public DateOnly ToDateOnly()
        {
            long n = _unixDay + 719_162L;
            if (n < 0 || n > DateOnly.MaxValue.DayNumber)
                throw new OverflowException("The instant " + ToStamp() + " is outside the range of DateOnly.");
            return DateOnly.FromDayNumber((int)n);
        }

        /// <summary>The UTC time of day, truncated to the tick. (EMT itself has no hours: this is for interop.)</summary>
        public TimeOnly ToTimeOnly() => new TimeOnly(_nsOfDay / 100L);
#endif

        public static explicit operator EmtInstant(DateTimeOffset value) => FromDateTimeOffset(value);
        public static explicit operator DateTimeOffset(EmtInstant value) => value.ToDateTimeOffset();
    }

    /// <summary>Opt-in extension methods: <c>using EarthMetricTime;</c> then <c>DateTimeOffset.UtcNow.ToEmt()</c>.</summary>
    public static class EmtExtensions
    {
        /// <summary>See <see cref="EmtInstant.FromDateTimeOffset"/>.</summary>
        public static EmtInstant ToEmt(this DateTimeOffset value) => EmtInstant.FromDateTimeOffset(value);

        /// <summary>See <see cref="EmtInstant.FromDateTime"/>: Unspecified kinds are rejected.</summary>
        public static EmtInstant ToEmt(this DateTime value) => EmtInstant.FromDateTime(value);

        /// <summary>See <see cref="EmtDuration.FromTimeSpan"/>.</summary>
        public static EmtDuration ToEmtDuration(this TimeSpan value) => EmtDuration.FromTimeSpan(value);

#if NET8_0_OR_GREATER
        /// <summary>See <see cref="EmtInstant.FromDateOnly(DateOnly)"/>: the date is read as a UTC day.</summary>
        public static EmtInstant ToEmt(this DateOnly value) => EmtInstant.FromDateOnly(value);
#endif
    }
}
