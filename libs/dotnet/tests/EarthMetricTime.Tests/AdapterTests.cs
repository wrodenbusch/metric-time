using System;
using System.Globalization;
using System.Numerics;
using System.Text.Json;
using Xunit;
using Xunit.Abstractions;

namespace EarthMetricTime.Tests
{
    public class AdapterTests
    {
        private readonly ITestOutputHelper _out;
        public AdapterTests(ITestOutputHelper output) => _out = output;

        private static readonly BigInteger EpochTicks = new DateTimeOffset(1970, 1, 1, 0, 0, 0, TimeSpan.Zero).UtcTicks;

        [Fact]
        public void DateTimeOffset_and_DateTime_over_every_vector_row()
        {
            int exact = 0, truncated = 0, outOfRange = 0;
            foreach (JsonElement r in Vectors.Section("instants"))
            {
                BigInteger ns = r.Big("unix_ns");
                EmtInstant t = EmtInstant.FromUnixNanoseconds(ns);
                // floor(ns / 100) + epoch, computed independently of the library
                BigInteger ticks = BigInteger.Divide(ns - (((ns % 100) + 100) % 100), 100) + EpochTicks;
                bool inRange = ticks >= DateTimeOffset.MinValue.UtcTicks && ticks <= DateTimeOffset.MaxValue.UtcTicks;
                if (!inRange)
                {
                    Assert.Throws<OverflowException>(() => t.ToDateTimeOffset());
                    Assert.Throws<OverflowException>(() => t.ToDateTimeUtc());
                    Assert.False(t.TryToDateTimeOffset(out _));
                    outOfRange++;
                    continue;
                }
                DateTimeOffset dto = t.ToDateTimeOffset();
                Assert.Equal(TimeSpan.Zero, dto.Offset);
                Assert.True(ticks == dto.UtcTicks, r.Str("unix_ns"));
                Assert.True(t.TryToDateTimeOffset(out DateTimeOffset dto2) && dto2 == dto);
                DateTime dt = t.ToDateTimeUtc();
                Assert.Equal(DateTimeKind.Utc, dt.Kind);
                Assert.Equal(dto.UtcDateTime, dt);

                EmtInstant back = EmtInstant.FromDateTimeOffset(dto);
                Assert.Equal(back, dto.ToEmt());
                Assert.Equal(back, dt.ToEmt());
                Assert.Equal(back, EmtInstant.FromDateTime(dt));
                Assert.Equal(back, (EmtInstant)dto);
                // a different offset is the same instant
                Assert.Equal(back, EmtInstant.FromDateTimeOffset(Shift(dto)));

                if (ns % 100 == 0)
                {
                    Assert.Equal(t, back);                      // whole ticks round-trip exactly
                    exact++;
                }
                else
                {
                    Assert.True(back < t);                      // truncated toward minus infinity, by less than a tick
                    Assert.True((t - back).Nanoseconds < 100);
                    Assert.True(back.UnixNanoseconds % 100 == 0);
                    truncated++;
                }
                // every date field survives (a tick never crosses a day boundary downward)
                Assert.Equal(r.Int("week_year"), back.WeekYear);
                Assert.Equal(r.Int("day"), back.Day);
                Assert.Equal(r.Int("weekday"), back.Weekday);
                Assert.Equal(r.Str("date"), back.ToDate());
                Assert.Equal(r.Str("stamp3"), back.ToStamp(3));

                // independent oracle: the BCL's own ISO 8601 week rules
                Assert.Equal(ISOWeek.GetYear(dt), t.WeekYear);
                Assert.Equal(ISOWeek.GetWeekOfYear(dt), t.IsoWeek);
                Assert.Equal(((int)dt.DayOfWeek + 6) % 7, t.Weekday);
                Assert.Equal(ISOWeek.GetWeeksInYear(t.WeekYear) == 53, t.IsLongYear);
                Assert.Equal(dt.TimeOfDay, t.TimeOfDay);
                Assert.Equal(dto.ToUnixTimeMilliseconds(), t.ToUnixMilliseconds());
                Assert.Equal(dto.ToUnixTimeSeconds(), t.ToUnixSeconds());
                Assert.Equal(EmtInstant.FromDateTimeOffset(DateTimeOffset.FromUnixTimeMilliseconds(dto.ToUnixTimeMilliseconds())),
                             EmtInstant.FromUnixMilliseconds(t.ToUnixMilliseconds()));
                Assert.Equal(EmtInstant.FromDateTimeOffset(DateTimeOffset.FromUnixTimeSeconds(dto.ToUnixTimeSeconds())),
                             EmtInstant.FromUnixSeconds(t.ToUnixSeconds()));
#if !EMT_NETSTANDARD_ASSET
                DateOnly date = t.ToDateOnly();
                Assert.Equal(DateOnly.FromDateTime(dt), date);
                Assert.Equal(TimeOnly.FromDateTime(dt), t.ToTimeOnly());
                Assert.Equal(back, EmtInstant.FromDateOnly(date, t.ToTimeOnly()));
                Assert.Equal(t.StartOfDay, date.ToEmt());
                Assert.Equal(t.StartOfDay, EmtInstant.FromDateOnly(date));
#endif
            }
            _out.WriteLine($"DateTimeOffset/DateTime adapter rows: exact round trip {exact}, truncated to the 100 ns tick {truncated}, out of range (throws) {outOfRange}");
            Assert.True(exact > 2000 && truncated > 2000 && outOfRange > 100);
        }

        private static DateTimeOffset Shift(DateTimeOffset dto)
        {
            // stay inside DateTimeOffset's local-clock range near its ends
            try { return dto.ToOffset(TimeSpan.FromHours(5.5)); }
            catch (ArgumentOutOfRangeException) { return dto.ToOffset(TimeSpan.FromHours(-8)); }
        }

        [Fact]
        public void DateTime_kinds()
        {
            var utc = new DateTime(2026, 12, 10, 12, 48, 57, DateTimeKind.Utc).AddTicks(6_000_000);   // 12:48:57.6 = .534
            Assert.Equal("2026@346.534", EmtInstant.FromDateTime(utc).ToStamp(3));
            var unspecified = DateTime.SpecifyKind(utc, DateTimeKind.Unspecified);
            Assert.Throws<ArgumentException>(() => EmtInstant.FromDateTime(unspecified));
            Assert.Throws<ArgumentException>(() => unspecified.ToEmt());
            Assert.Equal("2026@346.534", EmtInstant.FromDateTimeAssumingUtc(unspecified).ToStamp(3));
            DateTime local = utc.ToLocalTime();
            Assert.Equal(DateTimeKind.Local, local.Kind);
            Assert.Equal(EmtInstant.FromDateTime(utc), EmtInstant.FromDateTime(local));
            // the instant, not the wall clock: a +14:00 wall clock on "the next Gregorian day" is the same EMT stamp
            var kiritimati = new DateTimeOffset(2027, 1, 1, 13, 0, 0, TimeSpan.FromHours(14));
            Assert.Equal("2026@367", kiritimati.ToEmt().ToDate());
            Assert.Equal("2026@368", new DateTimeOffset(2027, 1, 1, 0, 0, 0, TimeSpan.Zero).ToEmt().ToDate());
        }

        [Fact]
        public void Bcl_limits()
        {
            Assert.Equal(DateTimeOffset.MinValue, EmtInstant.FromDateTimeOffset(DateTimeOffset.MinValue).ToDateTimeOffset());
            Assert.Equal(DateTimeOffset.MaxValue, EmtInstant.FromDateTimeOffset(DateTimeOffset.MaxValue).ToDateTimeOffset());
            Assert.Equal("0001@000.00000", EmtInstant.FromDateTimeOffset(DateTimeOffset.MinValue).ToStamp());   // 0001-01-01 was a Monday
            Assert.Throws<OverflowException>(() => EmtInstant.FromDateTimeOffset(DateTimeOffset.MinValue).PlusNanoseconds(-1).ToDateTimeOffset());
            Assert.Throws<OverflowException>(() => EmtInstant.FromDateTimeOffset(DateTimeOffset.MaxValue).PlusNanoseconds(100).ToDateTimeOffset());
            Assert.Equal(DateTimeOffset.MaxValue, EmtInstant.FromDateTimeOffset(DateTimeOffset.MaxValue).PlusNanoseconds(99).ToDateTimeOffset());
            Assert.Equal(EmtInstant.FromUnixMilliseconds(-1), EmtInstant.FromUnixNanoseconds(-1_000_000L));
            Assert.Equal(-1, EmtInstant.FromUnixNanoseconds(-1L).ToUnixMilliseconds());
            Assert.Equal(-1, EmtInstant.FromUnixNanoseconds(-1L).ToUnixSeconds());
            Assert.Equal(EmtInstant.FromUnixSeconds(-86_401), EmtInstant.FromUnixDay(-2, 86_399_000_000_000L));
            EmtInstant now = EmtInstant.Now;                         // reads the clock, never sets it
            Assert.True(now.WeekYear >= 2026);
#if !EMT_NETSTANDARD_ASSET
            Assert.InRange((EmtInstant.GetNow(TimeProvider.System) - now).Nanoseconds, 0, 60_000_000_000L);
            Assert.Throws<OverflowException>(() => EmtInstant.Parse("10000@000").ToDateOnly());
            Assert.Throws<OverflowException>(() => EmtInstant.Parse("0000@000").ToDateOnly());
#endif
        }

        [Fact]
        public void TimeSpan_durations()
        {
            Assert.Equal("0.062d", TimeSpan.FromMinutes(90).ToEmtDuration().ToString());
            Assert.Equal("62.5md", TimeSpan.FromMinutes(90).ToEmtDuration().ToString(EmtDurationUnit.Millidays, 1));
            Assert.Equal(TimeSpan.FromMinutes(90), EmtDuration.FromNanoseconds(5_400_000_000_000L).ToTimeSpan());
            Assert.Equal(TimeSpan.FromTicks(-1), EmtDuration.FromNanoseconds(-199).ToTimeSpan());       // toward zero
            Assert.Equal(TimeSpan.FromTicks(1), EmtDuration.FromNanoseconds(199).ToTimeSpan());
            Assert.Equal(TimeSpan.MaxValue, EmtDuration.FromTimeSpan(TimeSpan.MaxValue).ToTimeSpan());
            Assert.Equal(TimeSpan.MinValue, EmtDuration.FromTimeSpan(TimeSpan.MinValue).ToTimeSpan());
            Assert.Throws<OverflowException>(() => (EmtDuration.FromTimeSpan(TimeSpan.MaxValue) + EmtDuration.FromNanoseconds(100)).ToTimeSpan());
            EmtInstant t = EmtInstant.Parse("2026@346.534");
            Assert.Equal(t.PlusDays(-10_675_199).PlusNanoseconds(-(long)(TimeSpan.MaxValue.Ticks % 864_000_000_000L) * 100), t - TimeSpan.MaxValue);
            Assert.Equal(t, t + TimeSpan.MinValue - TimeSpan.MinValue);
        }
    }
}
