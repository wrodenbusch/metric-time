using System;
using System.Collections.Generic;
using System.Globalization;
using System.Numerics;
using System.Text.Json;
using Xunit;
using Xunit.Abstractions;

namespace EarthMetricTime.Tests
{
    /// <summary>SPEC §3 draft 3: durations parse as <c>-?DIGITS[.DIGITS](d|md|ud|µd)</c>, strictly; draft 5: the smallest magnitude inside the written interval, else truncated toward zero.</summary>
    public class DurationParseTests
    {
        private readonly ITestOutputHelper _out;
        public DurationParseTests(ITestOutputHelper output) => _out = output;

        private static readonly BigInteger MaxTimeSpanNs = new BigInteger(TimeSpan.MaxValue.Ticks) * 100;

        [Fact]
        public void Duration_ok_every_row()
        {
            var rows = Vectors.Section("duration_ok");
            Assert.Equal(27, rows.Count);                 // draft 7 appended 10 rows (dd, cd, …)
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
            Assert.Equal(26, inTimeSpan);
            Assert.Equal(new[] { "123456789.123456789d" }, beyondTimeSpan);
            _out.WriteLine($"duration_ok: {rows.Count}; through TimeSpan: {inTimeSpan}; beyond TimeSpan: {string.Join(", ", beyondTimeSpan)}");
        }

        [Fact]
        public void Duration_bad_is_rejected()
        {
            var rows = Vectors.Strings("duration_bad");
            Assert.Equal(26, rows.Count);                 // draft 7: 1dd/1cd removed, new bad strings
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

            // the smallest magnitude inside the written interval (else truncation), with the sign applied afterwards
            Assert.Equal(new BigInteger(86_399_999_913_600), EmtDuration.ParseNanoseconds("0.999999999d"));
            Assert.Equal(BigInteger.Zero, EmtDuration.ParseNanoseconds("0.000000000000000001d"));
            Assert.Equal(BigInteger.Zero, EmtDuration.ParseNanoseconds("-0.000000000000000001d"));
            Assert.Equal(new BigInteger(-43_200_000), EmtDuration.ParseNanoseconds("-0.5ud"));
            Assert.Equal(EmtDuration.ParseNanoseconds("0.0000001ud"), -EmtDuration.ParseNanoseconds("-0.0000001ud"));
            Assert.Equal(new BigInteger(9), EmtDuration.ParseNanoseconds("0.0000001ud"));       // [8.64, 17.28) ns
            Assert.Equal(new BigInteger(-9), EmtDuration.ParseNanoseconds("-0.0000001ud"));
            Assert.Equal(BigInteger.One, EmtDuration.ParseNanoseconds("0.00000000000001d"));    // [0.864, 1.728) ns
            Assert.Equal(BigInteger.MinusOne, EmtDuration.ParseNanoseconds("-0.000000000000011574d"));
            Assert.Equal(EmtDuration.Parse("10ud"), EmtDuration.Parse("10\u00B5d"));
            Assert.Equal(EmtDuration.FromMillidays(1000), EmtDuration.Parse("1d"));

            // to TimeSpan: toward zero at the tick, both signs; the exact ends of the range
            // to TimeSpan the rule is applied at the 100 ns tick, from the written digits
            Assert.Equal(TimeSpan.FromTicks(1), EmtDuration.ParseTimeSpan("0.000001ud"));       // [86.4, 172.8) ns holds tick 1
            Assert.Equal(TimeSpan.FromTicks(9), EmtDuration.ParseTimeSpan("0.00001ud"));        // [864, 1728) ns: earliest tick is 9
            Assert.Equal(TimeSpan.FromTicks(-9), EmtDuration.ParseTimeSpan("-0.00001ud"));
            Assert.Equal(TimeSpan.Zero, EmtDuration.ParseTimeSpan("0.0000001ud"));              // [8.64, 17.28) ns holds no tick: truncated
            Assert.Equal(TimeSpan.Zero, EmtDuration.ParseTimeSpan("-0.0000001ud"));
            Assert.Equal(TimeSpan.FromTicks(1), EmtDuration.ParseTimeSpan("0.0000011ud"));      // [95.04, 103.68) ns holds tick 1 ...
            Assert.Equal(TimeSpan.Zero, EmtDuration.Parse("0.0000011ud").ToTimeSpan());         // ... but 96 ns truncates to 0
            Assert.True(EmtDuration.TryParseTimeSpan("0.00001ud", out TimeSpan nine) && nine.Ticks == 9);
            Assert.Equal(TimeSpan.FromDays(10_675_199), EmtDuration.ParseTimeSpan("10675199d"));
            Assert.Throws<OverflowException>(() => EmtDuration.ParseTimeSpan("10675200d"));
            Assert.Throws<OverflowException>(() => EmtDuration.ParseTimeSpan("-10675200d"));
            Assert.Throws<OverflowException>(() => EmtDuration.FromNanoseconds(MaxTimeSpanNs + 100).ToTimeSpan());
            Assert.Equal(TimeSpan.MaxValue, EmtDuration.FromNanoseconds(MaxTimeSpanNs + 99).ToTimeSpan());

            // an integer part up to the library limit (30 digits) is exact; longer is rejected (review should-fix 3)
            Assert.Equal(BigInteger.Parse("1" + new string('0', 29)) * 86_400_000_000_000, EmtDuration.ParseNanoseconds("1" + new string('0', 29) + "d"));
            Assert.False(EmtDuration.TryParse("1" + new string('0', 40) + "d", out _));
        }

        private static readonly (string Key, EmtDurationUnit Unit, int Precision)[] RoundtripForms =
        {
            ("d18", EmtDurationUnit.Days, 18), ("d14", EmtDurationUnit.Days, 14), ("md15", EmtDurationUnit.Millidays, 15),
            ("ud12", EmtDurationUnit.Microdays, 12), ("d6", EmtDurationUnit.Days, 6),
        };

        /// <summary>The draft 5 rule at tick resolution, worked out here from the written text independently of the
        /// library: smallest whole-tick magnitude t with t*100*scale >= units*day, if it is below (units+1)*day; else floor.</summary>
        private static BigInteger ExpectedTicks(string text)
        {
            bool neg = text[0] == '-';
            string body = text.TrimStart('-');
            int unitAt = body.IndexOfAny(new[] { 'd', 'm', 'u' });
            string unit = body.Substring(unitAt), number = body.Substring(0, unitAt);
            int dot = number.IndexOf('.');
            string digits = dot < 0 ? number : number.Remove(dot, 1);
            int fracLen = dot < 0 ? 0 : number.Length - dot - 1;
            BigInteger scale = BigInteger.Pow(10, fracLen) * (unit == "d" ? 1 : unit == "md" ? 1_000 : 1_000_000) * 100;
            BigInteger lo = BigInteger.Parse(digits, CultureInfo.InvariantCulture) * 86_400_000_000_000, hi = lo + 86_400_000_000_000;
            BigInteger floor = BigInteger.DivRem(lo, scale, out BigInteger rem);
            BigInteger c = rem.IsZero ? floor : floor + 1;
            BigInteger t = c * scale < hi ? c : floor;
            return neg ? -t : t;
        }

        [Fact]
        public void Duration_roundtrip_every_row()
        {
            var rows = Vectors.Section("duration_roundtrip");
            Assert.Equal(200, rows.Count);
            int checks = 0, tickChecks = 0, tickDiffers = 0;
            foreach (JsonElement r in rows)
            {
                BigInteger ns = r.Big("ns");
                EmtDuration d = EmtDuration.FromNanoseconds(ns);
                foreach (var (key, unit, p) in RoundtripForms)
                {
                    string text = r.Str(key);
                    BigInteger parsed = r.Big("parsed_" + key);
                    Assert.Equal(text, d.ToString(unit, p));                                    // format
                    Assert.Equal(text, d.ToString(key, null));                                  // ... and via the format string
                    Assert.Equal(parsed, EmtDuration.ParseNanoseconds(text));                   // parse
                    Assert.Equal(text, EmtDuration.Parse(text).ToString(unit, p));              // format(parse(s)) == s
                    if (key != "d6") Assert.Equal(ns, parsed);                                  // these four are lossless
                    checks++;

                    // TimeSpan: the same rule at the tick, from the written digits
                    BigInteger ticks = ExpectedTicks(text);
                    Assert.True(BigInteger.Abs(ticks) <= TimeSpan.MaxValue.Ticks);
                    Assert.Equal(new TimeSpan((long)ticks), EmtDuration.ParseTimeSpan(text));
                    Assert.True(EmtDuration.TryParseTimeSpan(text, out TimeSpan ts) && ts.Ticks == ticks, text);
                    if (parsed % 100 == 0) Assert.Equal(parsed / 100, ticks);                   // a whole-tick result is that tick
                    if (ticks != parsed / 100) tickDiffers++;
                    tickChecks++;
                }
            }
            Assert.Equal(1000, checks);
            Assert.Equal(1000, tickChecks);
            _out.WriteLine($"duration_roundtrip: {rows.Count} rows x 5 forms = {checks}; TimeSpan parses: {tickChecks}, of which {tickDiffers} differ from truncating the nanosecond result");
        }

        [Fact]
        public void Formatted_durations_reformat_to_the_same_text()
        {
            int n = 0;
            foreach (JsonElement r in Vectors.Section("durations"))
            {
                BigInteger ns = r.Big("ns");
                EmtDuration d = EmtDuration.FromNanoseconds(ns);
                foreach (EmtDurationUnit unit in new[] { EmtDurationUnit.Days, EmtDurationUnit.Millidays, EmtDurationUnit.Microdays })
                    foreach (int p in new[] { 0, 1, 3, 6, 12, 14, 18 })
                    {
                        string text = d.ToString(unit, p);
                        BigInteger back = EmtDuration.ParseNanoseconds(text);
                        Assert.True(BigInteger.Abs(back) <= BigInteger.Abs(ns), text);             // never further from zero
                        Assert.Equal(text, EmtDuration.FromNanoseconds(back).ToString(unit, p));   // format(parse(s)) == s
                        // 14 fraction digits of a day (11 of a milliday, 8 of a microday) carry a nanosecond exactly
                        if (p >= 14) Assert.Equal(ns, back);
                        n++;
                    }
            }
            Assert.Equal(9 * 21, n);
        }
    }
}
