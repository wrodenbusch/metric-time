using System;
using System.Collections;
using System.Diagnostics;
using System.Numerics;
using System.Text.Json;
using Xunit;

namespace EarthMetricTime.Tests
{
    /// <summary>Regression tests for the 2026-12-10 pre-release review of this package.</summary>
    public class ReviewFixTests
    {
        private sealed record Dto(EmtDuration Length, EmtInstant At);

        /// <summary>Review blocker 2: an EmtDuration used to serialise field by field and read back as zero.</summary>
        [Fact]
        public void Duration_json_round_trips_losslessly()
        {
            Assert.Equal("\"1.000000000000000000d\"", JsonSerializer.Serialize(EmtDuration.FromDays(1)));
            Assert.Equal(EmtDuration.FromDays(1), JsonSerializer.Deserialize<EmtDuration>(JsonSerializer.Serialize(EmtDuration.FromDays(1))));
            var rows = Vectors.Section("duration_roundtrip");
            Assert.Equal(200, rows.Count);
            foreach (JsonElement r in rows)
            {
                foreach (BigInteger ns in new[] { r.Big("ns"), -r.Big("ns") })
                {
                    var d = EmtDuration.FromNanoseconds(ns);
                    string json = JsonSerializer.Serialize(d);
                    Assert.Equal(d, JsonSerializer.Deserialize<EmtDuration>(json));
                    var dto = new Dto(d, EmtInstant.UnixEpoch);
                    Assert.Equal(dto, JsonSerializer.Deserialize<Dto>(JsonSerializer.Serialize(dto)));
                }
            }
            Assert.Equal(EmtDuration.Parse("62.5md"), JsonSerializer.Deserialize<EmtDuration>("\"62.5md\""));
            Assert.Equal(EmtDuration.Parse("10ud"), JsonSerializer.Deserialize<EmtDuration>("\"10\\u00b5d\""));
            foreach (string bad in new[] { "0", "null", "{}", "\"1.5\"", "\"1.5 d\"", "{\"Nanoseconds\":{\"IsZero\":false}}" })
                Assert.Throws<JsonException>(() => JsonSerializer.Deserialize<EmtDuration>(bad));
        }

        /// <summary>Review should-fix 3: a million-digit duration took seconds of CPU; now rejected at once.</summary>
        [Fact]
        public void Huge_duration_digits_are_rejected_fast()
        {
            string million = "1" + new string('0', 1_000_000) + "d";
            var sw = Stopwatch.StartNew();
            Assert.False(EmtDuration.TryParse(million, out _));
            Assert.False(EmtDuration.TryParse("1" + new string('0', 999_990) + ".5md", out _));
            Assert.False(EmtDuration.TryParseTimeSpan(million, out _));
            Assert.Throws<FormatException>(() => EmtDuration.Parse(million));
            Assert.Throws<JsonException>(() => JsonSerializer.Deserialize<EmtDuration>(JsonSerializer.Serialize(million)));
            sw.Stop();
            Assert.True(sw.ElapsedMilliseconds < 500, $"took {sw.ElapsedMilliseconds} ms");
            // the limit is 30 integer digits, with up to 18 fraction digits
            string thirty = "1" + new string('0', 29);
            Assert.Equal(BigInteger.Parse(thirty) * EmtCalendar.NanosecondsPerDay, EmtDuration.Parse(thirty + "d").Nanoseconds);
            Assert.True(EmtDuration.TryParse("-" + thirty + ".123456789012345678ud", out _));
            Assert.False(EmtDuration.TryParse(thirty + "0d", out _));
            Assert.Equal(30, EmtDuration.MaxIntegerDigits);
            // the other parsers were already bounded
            sw.Restart();
            Assert.False(EmtInstant.TryParse(new string('1', 2_000_000) + "@001", out _));
            Assert.False(EmtInstant.TryParse("mjd" + new string('1', 2_000_000), out _));
            Assert.False(EmtWords.TryParse(new string('1', 2_000_000) + " day 001", out _, out _));
            Assert.True(sw.ElapsedMilliseconds < 1000, $"took {sw.ElapsedMilliseconds} ms");
        }

        /// <summary>Review should-fix 8: leaving the supported range throws OverflowException from every arithmetic method.</summary>
        [Fact]
        public void Arithmetic_out_of_range_always_throws_overflow()
        {
            EmtInstant max = EmtInstant.MaxValue, min = EmtInstant.MinValue;
            Assert.Throws<OverflowException>(() => max.Plus(EmtDuration.FromNanoseconds(1)));
            Assert.Throws<OverflowException>(() => min.Minus(EmtDuration.FromNanoseconds(1)));
            Assert.Throws<OverflowException>(() => max + EmtDuration.FromDays(1));
            Assert.Throws<OverflowException>(() => max.PlusDays(1));
            Assert.Throws<OverflowException>(() => max.PlusDays(long.MaxValue));
            Assert.Throws<OverflowException>(() => min.PlusDays(long.MinValue));
            Assert.Throws<OverflowException>(() => max.PlusWeeks(1));
            Assert.Throws<OverflowException>(() => max.PlusWeeks(long.MaxValue));
            Assert.Throws<OverflowException>(() => max.PlusNanoseconds(1));
            Assert.Throws<OverflowException>(() => max.Plus(TimeSpan.FromTicks(1)));
            Assert.Throws<OverflowException>(() => min.Minus(TimeSpan.FromTicks(1)));
            Assert.Throws<OverflowException>(() => max.PlusYears(1));
            Assert.Throws<OverflowException>(() => min.PlusYears(-1));
            Assert.Throws<OverflowException>(() => max.ToUnixMilliseconds());
            // a day missing from the target year, in Throw mode, is still an argument error (unchanged)
            Assert.Throws<ArgumentOutOfRangeException>(() => EmtInstant.FromFields(2026, 364).PlusYears(1, YearOverflow.Throw));
        }

        /// <summary>Review nit 9: an undefined YearOverflow value is rejected rather than treated as Throw.</summary>
        [Fact]
        public void Undefined_year_overflow_value_is_rejected()
        {
            var e = Assert.Throws<ArgumentOutOfRangeException>(() => EmtInstant.FromFields(2026, 10).PlusYears(1, (YearOverflow)7));
            Assert.Equal("overflow", e.ParamName);
        }

        /// <summary>Review nit 10: precision digits in format strings are canonical ("S5", never "S05").</summary>
        [Fact]
        public void Format_strings_reject_zero_padded_precision()
        {
            EmtInstant t = EmtInstant.Parse("2026@346.534");
            foreach (string f in new[] { "S05", "T03", "M00", "R01" })
                Assert.Throws<FormatException>(() => t.ToString(f, null));
            Assert.Equal("2026@346.53400", t.ToString("S5", null));
            Assert.Equal("2026@346.5340000000", t.ToString("S10", null));
            Assert.Throws<FormatException>(() => EmtDuration.Zero.ToString("d03", null));
            Assert.Equal("0.000d", EmtDuration.Zero.ToString("d3", null));
        }

        /// <summary>Review nit 11: EmtDuration sorts in non-generic collections.</summary>
        [Fact]
        public void Duration_is_non_generic_comparable()
        {
            var list = new ArrayList { EmtDuration.FromDays(2), EmtDuration.FromDays(-1), EmtDuration.Zero };
            list.Sort();
            Assert.Equal(new object[] { EmtDuration.FromDays(-1), EmtDuration.Zero, EmtDuration.FromDays(2) }, list.ToArray());
            Assert.Equal(1, ((IComparable)EmtDuration.Zero).CompareTo(null));
            Assert.Throws<ArgumentException>(() => ((IComparable)EmtDuration.Zero).CompareTo("0d"));
        }
    }
}
