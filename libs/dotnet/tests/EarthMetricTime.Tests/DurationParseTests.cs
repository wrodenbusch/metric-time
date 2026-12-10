using System;
using System.Collections.Generic;
using System.Globalization;
using System.Numerics;
using System.Text.Json;
using Xunit;
using Xunit.Abstractions;

namespace EarthMetricTime.Tests
{
    /// <summary>SPEC §3 draft 3: durations parse as <c>-?DIGITS[.DIGITS](d|md|ud|µd)</c>, strictly, truncated toward zero.</summary>
    public class DurationParseTests
    {
        private readonly ITestOutputHelper _out;
        public DurationParseTests(ITestOutputHelper output) => _out = output;

        private static readonly BigInteger MaxTimeSpanNs = new BigInteger(TimeSpan.MaxValue.Ticks) * 100;

        [Fact]
        public void Duration_ok_every_row()
        {
            var rows = Vectors.Section("duration_ok");
            Assert.Equal(17, rows.Count);
            var beyondTimeSpan = new List<string>();
            int inTimeSpan = 0;
            foreach (JsonElement r in rows)
            {
                string input = r.Str("input");
                BigInteger want = r.Big("ns");
                Assert.True(EmtDuration.TryParse(input, out EmtDuration d), input);
                Assert.Equal(want, d.Nanoseconds);
                Assert.Equal(want, EmtDuration.Parse(input).Nanoseconds);
                Assert.Equal(want, EmtDuration.ParseNanoseconds(input));
                Assert.True(EmtDuration.TryParseNanoseconds(input, out BigInteger ns) && ns == want, input);
#if !EMT_NETSTANDARD_ASSET
                Assert.Equal(want, EmtDuration.Parse(input, CultureInfo.GetCultureInfo("de-DE")).Nanoseconds);
                Assert.True(EmtDuration.TryParse(input, CultureInfo.GetCultureInfo("ar-SA"), out EmtDuration viaProvider) && viaProvider == d);
#endif
                // TimeSpan: truncated toward zero to the 100 ns tick, or OverflowException out of range
                if (BigInteger.Abs(want) / 100 <= TimeSpan.MaxValue.Ticks)
                {
                    var expected = new TimeSpan((long)(want / 100));
                    Assert.Equal(expected, EmtDuration.ParseTimeSpan(input));
                    Assert.True(EmtDuration.TryParseTimeSpan(input, out TimeSpan ts) && ts == expected, input);
                    inTimeSpan++;
                }
                else
                {
                    Assert.Throws<OverflowException>(() => EmtDuration.ParseTimeSpan(input));
                    Assert.False(EmtDuration.TryParseTimeSpan(input, out _));
                    beyondTimeSpan.Add(input);
                }
            }
            Assert.Equal(16, inTimeSpan);
            Assert.Equal(new[] { "123456789.123456789d" }, beyondTimeSpan);
            _out.WriteLine($"duration_ok: {rows.Count}; through TimeSpan: {inTimeSpan}; beyond TimeSpan: {string.Join(", ", beyondTimeSpan)}");
        }

        [Fact]
        public void Duration_bad_is_rejected()
        {
            var rows = Vectors.Strings("duration_bad");
            Assert.Equal(20, rows.Count);
            CultureInfo saved = CultureInfo.CurrentCulture;
            try
            {
                foreach (string culture in new[] { "", "de-DE", "tr-TR", "ar-SA", "hi-IN" })
                {
                    CultureInfo.CurrentCulture = CultureInfo.GetCultureInfo(culture);
                    foreach (string s in rows)
                    {
                        Assert.False(EmtDuration.TryParse(s, out _), "accepted: [" + s + "]");
                        Assert.False(EmtDuration.TryParseNanoseconds(s, out _), "accepted: [" + s + "]");
                        Assert.False(EmtDuration.TryParseTimeSpan(s, out _), "accepted: [" + s + "]");
                        Assert.Throws<FormatException>(() => EmtDuration.Parse(s));
                        Assert.Throws<FormatException>(() => EmtDuration.ParseTimeSpan(s));
                    }
                }
            }
            finally { CultureInfo.CurrentCulture = saved; }
            _out.WriteLine($"duration_bad: {rows.Count}");
        }

        [Fact]
        public void Duration_parse_details()
        {
            Assert.False(EmtDuration.TryParse(null, out _));
            Assert.Throws<ArgumentNullException>(() => EmtDuration.Parse(null!));
            foreach (string s in new[] { "1d\n", "\n1d", "1\u00A0d", "١d", "１d", "1.٥d", "1Ud", "1μd" /* Greek mu, not the micro sign */, "1.0000000000000000000d", "00d", "-01d", "1.5 md" })
                Assert.False(EmtDuration.TryParse(s, out _), "accepted: [" + s + "]");

            // truncation toward zero, with the sign applied afterwards
            Assert.Equal(new BigInteger(86_399_999_913_600), EmtDuration.ParseNanoseconds("0.999999999d"));
            Assert.Equal(BigInteger.Zero, EmtDuration.ParseNanoseconds("0.000000000000000001d"));
            Assert.Equal(BigInteger.Zero, EmtDuration.ParseNanoseconds("-0.000000000000000001d"));
            Assert.Equal(new BigInteger(-43_200_000), EmtDuration.ParseNanoseconds("-0.5ud"));
            Assert.Equal(EmtDuration.ParseNanoseconds("0.0000001ud"), -EmtDuration.ParseNanoseconds("-0.0000001ud"));
            Assert.Equal(new BigInteger(8), EmtDuration.ParseNanoseconds("0.0000001ud"));       // 8.64 ns
            Assert.Equal(new BigInteger(-8), EmtDuration.ParseNanoseconds("-0.0000001ud"));
            Assert.Equal(EmtDuration.Parse("10ud"), EmtDuration.Parse("10\u00B5d"));
            Assert.Equal(EmtDuration.FromMillidays(1000), EmtDuration.Parse("1d"));

            // to TimeSpan: toward zero at the tick, both signs; the exact ends of the range
            Assert.Equal(TimeSpan.Zero, EmtDuration.ParseTimeSpan("0.000001ud"));               // 86.4 ns -> 0 ticks
            Assert.Equal(TimeSpan.FromTicks(8), EmtDuration.ParseTimeSpan("0.00001ud"));        // 864 ns
            Assert.Equal(TimeSpan.FromTicks(-8), EmtDuration.ParseTimeSpan("-0.00001ud"));
            Assert.Equal(TimeSpan.FromDays(10_675_199), EmtDuration.ParseTimeSpan("10675199d"));
            Assert.Throws<OverflowException>(() => EmtDuration.ParseTimeSpan("10675200d"));
            Assert.Throws<OverflowException>(() => EmtDuration.ParseTimeSpan("-10675200d"));
            Assert.Throws<OverflowException>(() => EmtDuration.FromNanoseconds(MaxTimeSpanNs + 100).ToTimeSpan());
            Assert.Equal(TimeSpan.MaxValue, EmtDuration.FromNanoseconds(MaxTimeSpanNs + 99).ToTimeSpan());

            // an integer part of any length is exact
            Assert.Equal(BigInteger.Parse("1" + new string('0', 40)) * 86_400_000_000_000, EmtDuration.ParseNanoseconds("1" + new string('0', 40) + "d"));
        }

        [Fact]
        public void Formatted_durations_parse_back_within_one_unit_of_the_last_digit()
        {
            int n = 0;
            foreach (JsonElement r in Vectors.Section("durations"))
            {
                BigInteger ns = r.Big("ns");
                EmtDuration d = EmtDuration.FromNanoseconds(ns);
                foreach (var (unit, perDay) in new[] { (EmtDurationUnit.Days, 1L), (EmtDurationUnit.Millidays, 1_000L), (EmtDurationUnit.Microdays, 1_000_000L) })
                    foreach (int p in new[] { 0, 3, 6, 18 })
                    {
                        string text = d.ToString(unit, p);
                        BigInteger back = EmtDuration.ParseNanoseconds(text);
                        // format truncates toward zero and so does parse: never further from zero than the original,
                        // and less than one unit of the last written digit nearer to it
                        Assert.True(BigInteger.Abs(back) <= BigInteger.Abs(ns), text);
                        BigInteger step = new BigInteger(86_400_000_000_000) / perDay;      // ns per unit
                        Assert.True((BigInteger.Abs(ns) - BigInteger.Abs(back)) * BigInteger.Pow(10, p) < step + BigInteger.Pow(10, p), text);
                        // Unlike a stamp, a duration is NOT guaranteed to re-format to the same text: both directions
                        // truncate toward zero, so 1 ns -> "0.000000000000011574d" -> 0 ns. Whole-nanosecond text is stable:
                        if (p <= 3 && unit == EmtDurationUnit.Days)
                            Assert.Equal(text, EmtDuration.FromNanoseconds(back).ToString(unit, p));
                        n++;
                    }
            }
            Assert.Equal(9 * 12, n);
        }
    }
}
