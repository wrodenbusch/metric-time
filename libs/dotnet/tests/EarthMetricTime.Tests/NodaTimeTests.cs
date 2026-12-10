using System;
using System.Numerics;
using System.Text.Json;
using EarthMetricTime.NodaTime;
using NodaTime;
using NodaTime.Calendars;
using Xunit;
using Xunit.Abstractions;

namespace EarthMetricTime.Tests
{
    public class NodaTimeTests
    {
        private readonly ITestOutputHelper _out;
        public NodaTimeTests(ITestOutputHelper output) => _out = output;

        [Fact]
        public void Instant_round_trip_over_every_vector_row()
        {
            BigInteger min = Instant.MinValue.ToUnixTimeTicks() * (BigInteger)100;
            BigInteger max = (Instant.MaxValue - NodaConstants.UnixEpoch).ToBigIntegerNanoseconds();
            int exact = 0, outOfRange = 0;
            foreach (JsonElement r in Vectors.Section("instants"))
            {
                BigInteger ns = r.Big("unix_ns");
                EmtInstant t = EmtInstant.FromUnixNanoseconds(ns);
                if (ns < min || ns > max)
                {
                    Assert.Throws<OverflowException>(() => t.ToInstant());
                    outOfRange++;
                    continue;
                }
                Instant i = t.ToInstant();
                Assert.True((i - NodaConstants.UnixEpoch).ToBigIntegerNanoseconds() == ns, r.Str("unix_ns"));
                Assert.Equal(t, i.ToEmt());                                   // exact: NodaTime is nanosecond-resolution
                ZonedDateTime utc = t.ToZonedDateTimeUtc();
                Assert.Equal(t, utc.ToEmt());
                Assert.Equal(t, utc.ToOffsetDateTime().ToEmt());
                Assert.Equal(t, i.InZone(DateTimeZone.ForOffset(Offset.FromHours(-11))).ToEmt());
                LocalDate date = t.ToUtcLocalDate();
                Assert.Equal(utc.Date, date);
                Assert.Equal(t.StartOfDay, date.ToEmtAtStartOfUtcDay());
                // independent oracle: NodaTime's ISO week-year rule
                Assert.Equal(WeekYearRules.Iso.GetWeekYear(date), t.WeekYear);
                Assert.Equal(WeekYearRules.Iso.GetWeekOfWeekYear(date), t.IsoWeek);
                Assert.Equal((int)date.DayOfWeek, t.IsoWeekday);
                Assert.Equal(utc.NanosecondOfDay, t.NanosecondOfDay);
                exact++;
            }
            _out.WriteLine($"NodaTime adapter rows: exact round trip {exact}, out of range (throws) {outOfRange}");
            Assert.True(exact > 6000 && outOfRange > 50);
        }

        [Fact]
        public void Durations()
        {
            Assert.Equal("62.5md", Duration.FromMinutes(90).ToEmtDuration().ToString(EmtDurationUnit.Millidays, 1));
            Assert.Equal(Duration.FromMinutes(90), EmtDuration.FromMillidays(125).ToNodaDuration() - Duration.FromMinutes(90));
            Assert.Equal(Duration.FromNanoseconds(-1), EmtDuration.FromNanoseconds(-1).ToNodaDuration());
        }
    }
}
