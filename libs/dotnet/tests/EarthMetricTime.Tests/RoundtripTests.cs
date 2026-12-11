using System;
using System.Numerics;
using System.Text.Json;
using Xunit;
using Xunit.Abstractions;

namespace EarthMetricTime.Tests
{
    /// <summary>SPEC §3 draft 2: parsing returns the earliest representable instant inside the written interval.</summary>
    public class RoundtripTests
    {
        private static readonly BigInteger D = EmtCalendar.NanosecondsPerDay;
        private readonly ITestOutputHelper _out;
        public RoundtripTests(ITestOutputHelper output) => _out = output;

        private static readonly int[] Precisions = { 12, 14, 18 };

        private static BigInteger FloorDiv(BigInteger a, BigInteger b, out BigInteger rem)
        {
            BigInteger q = BigInteger.DivRem(a, b, out rem);
            if (rem.Sign < 0) { q -= 1; rem += b; }
            return q;
        }

        [Fact]
        public void Spec_version_is_draft_7()
        {
            Assert.Equal("1.0-draft7", Vectors.Root.GetProperty("spec_version").GetString());
        }

        [Fact]
        public void Roundtrip_section_every_row_at_nanosecond_resolution()
        {
            var rows = Vectors.Section("roundtrip");
            Assert.Equal(407, rows.Count);
            foreach (JsonElement r in rows)
            {
                BigInteger ns = r.Big("unix_ns");
                EmtInstant t = EmtInstant.FromUnixNanoseconds(ns);
                foreach (int p in Precisions)
                {
                    string stamp = r.Str("stamp" + p), mjd = r.Str("mjd" + p);
                    BigInteger parsed = r.Big("parsed" + p);
                    Assert.Equal(stamp, t.ToStamp(p));
                    Assert.Equal(mjd, t.ToMjd(p));
                    Assert.True(parsed == EmtInstant.Parse(stamp).UnixNanoseconds, stamp);
                    Assert.True(parsed == EmtInstant.Parse(mjd).UnixNanoseconds, mjd);
                    Assert.True(parsed == EmtInstant.Parse(t.ToRestricted(p)).UnixNanoseconds, stamp);
                    Assert.True(parsed == EmtInstant.ParseUrl(t.ToUrl(p)).UnixNanoseconds, stamp);
                    // format(parse(s), p) == s
                    Assert.Equal(stamp, EmtInstant.Parse(stamp).ToStamp(p));
                    Assert.Equal(mjd, EmtInstant.Parse(mjd).ToMjd(p));
                    if (p >= 14) Assert.True(parsed == ns, stamp);
                }
                string time18 = r.Str("time18");
                Assert.Equal(time18, t.ToTime(18));
                Assert.Equal(time18, EmtInstant.FormatTimeOfDay(t.NanosecondOfDay, 18));
                Assert.Equal(t.NanosecondOfDay, EmtInstant.ParseTimeOfDay(time18));
            }
            _out.WriteLine($"roundtrip rows: {rows.Count}, none skipped");
        }

        [Fact]
        public void Every_instant_survives_14_digits_and_every_string_survives_parse_then_format()
        {
            int n = 0;
            foreach (JsonElement r in Vectors.Section("instants"))
            {
                EmtInstant t = EmtInstant.FromUnixNanoseconds(r.Big("unix_ns"));
                foreach (int p in new[] { 14, 15, 18 })
                {
                    Assert.Equal(t, EmtInstant.Parse(t.ToStamp(p)));
                    Assert.Equal(t, EmtInstant.Parse(t.ToRestricted(p)));
                    Assert.Equal(t, EmtInstant.Parse(t.ToMjd(p)));
                }
                Assert.Equal(t.NanosecondOfDay, EmtInstant.ParseTimeOfDay(t.ToTime(18)));
                Assert.Equal(t.NanosecondOfDay, EmtInstant.ParseTimeOfDay(t.ToTime(14)));
                for (int p = 0; p <= 18; p++)
                {
                    string s = t.ToStamp(p), m = t.ToMjd(p);
                    EmtInstant back = EmtInstant.Parse(s), backMjd = EmtInstant.Parse(m);
                    Assert.Equal(s, back.ToStamp(p));
                    Assert.Equal(m, backMjd.ToMjd(p));
                    Assert.True(back <= t && backMjd <= t, s);
                    if (p >= 3)
                    {
                        string tm = t.ToTime(p);
                        Assert.Equal(tm, EmtInstant.FormatTimeOfDay(EmtInstant.ParseTimeOfDay(tm), p));
                    }
                }
                n++;
            }
            Assert.Equal(6576, n);
        }

        /// <summary>The rule at 100 ns: the expected tick is derived independently from the row's exact nanosecond
        /// instant — the written interval is [floor(ns·10^p/D), +1)/10^p day — not from the library's parser.</summary>
        private static BigInteger ExpectedAtResolution(BigInteger ns, int p, long res)
        {
            BigInteger scale = BigInteger.Pow(10, p);
            BigInteger units = FloorDiv(ns * scale, D, out _);
            BigInteger den = scale * res;
            BigInteger floor = FloorDiv(units * D, den, out BigInteger rem);
            BigInteger c = rem.IsZero ? floor : floor + 1;
            return (c * den < (units + 1) * D ? c : floor) * res;
        }

        [Fact]
        public void Roundtrip_section_at_tick_resolution_through_ParseDateTimeOffset()
        {
            int tested = 0, outOfRange = 0, differsFromTruncation = 0, fallbackToFloor = 0;
            foreach (JsonElement r in Vectors.Section("roundtrip"))
            {
                BigInteger ns = r.Big("unix_ns");
                EmtInstant t = EmtInstant.FromUnixNanoseconds(ns);
                if (!t.PlusDays(-1).TryToDateTimeOffset(out _) || !t.PlusDays(1).TryToDateTimeOffset(out _))
                {
                    outOfRange++;
                    Assert.False(EmtInstant.TryParseDateTimeOffset(r.Str("stamp14"), out _) && !t.TryToDateTimeOffset(out _));
                    continue;
                }
                tested++;
                foreach (int p in Precisions)
                {
                    BigInteger want = ExpectedAtResolution(ns, p, 100);
                    // sanity of the independent expectation at 1 ns: it reproduces the vector's parsedN
                    Assert.True(ExpectedAtResolution(ns, p, 1) == r.Big("parsed" + p));
                    foreach (string s in new[] { r.Str("stamp" + p), r.Str("mjd" + p), t.ToRestricted(p) })
                    {
                        DateTimeOffset got = EmtInstant.ParseDateTimeOffset(s);
                        Assert.Equal(TimeSpan.Zero, got.Offset);
                        BigInteger gotNs = EmtInstant.FromDateTimeOffset(got).UnixNanoseconds;
                        Assert.True(want == gotNs, s);
                        Assert.True(EmtInstant.TryParseDateTimeOffset(s, out DateTimeOffset got2) && got2 == got);
                        if (p == 12)
                        {
                            // the 12-digit interval (86.4 ns) may or may not hold a tick; when it does, text survives
                            bool inside = want * BigInteger.Pow(10, p) >= FloorDiv(ns * BigInteger.Pow(10, p), D, out _) * D;
                            if (inside) Assert.Equal(s, s.StartsWith("mjd", StringComparison.Ordinal) ? got.ToEmt().ToMjd(p) : (s.Contains("emt") ? got.ToEmt().ToRestricted(p) : got.ToEmt().ToStamp(p)));
                            else fallbackToFloor++;
                        }
                        if (gotNs != EmtInstant.FromDateTimeOffset(EmtInstant.Parse(s).ToDateTimeOffset()).UnixNanoseconds) differsFromTruncation++;
                    }
                }
                // a DateTimeOffset written with 14+ digits comes back exactly
                DateTimeOffset dto = t.ToDateTimeOffset();
                Assert.Equal(dto, EmtInstant.ParseDateTimeOffset(dto.ToEmt().ToStamp(14)));
                Assert.Equal(dto, EmtInstant.ParseDateTimeOffset(dto.ToEmt().ToMjd(18)));
            }
            Assert.Equal(407, tested + outOfRange);
            Assert.True(tested > 300);
            Assert.True(differsFromTruncation > 0);     // the tick rule is not the same as truncating the nanosecond parse
            _out.WriteLine($"tick-resolution roundtrip: {tested} rows tested, {outOfRange} out of DateTimeOffset range; " +
                           $"{differsFromTruncation} strings where the tick rule differs from truncating the ns result; " +
                           $"{fallbackToFloor} 12-digit strings whose interval holds no tick (floor fallback)");
            Assert.False(EmtInstant.TryParseDateTimeOffset("2025@364", out _));
            Assert.False(EmtInstant.TryParseDateTimeOffset("10000@000.1", out _));
            Assert.Throws<FormatException>(() => EmtInstant.ParseDateTimeOffset("2026@346.534 "));
            Assert.Throws<OverflowException>(() => EmtInstant.ParseDateTimeOffset("10000@000.1"));
            Assert.Equal(new DateTimeOffset(2026, 12, 10, 12, 48, 57, 600, TimeSpan.Zero), EmtInstant.ParseDateTimeOffset("2026@346.534"));
        }

        [Fact]
        public void Every_whole_tick_instant_survives_ParseDateTimeOffset_at_14_digits()
        {
            int n = 0;
            foreach (JsonElement r in Vectors.Section("instants"))
            {
                EmtInstant t = EmtInstant.FromUnixNanoseconds(r.Big("unix_ns"));
                if (!t.TryToDateTimeOffset(out DateTimeOffset dto)) continue;
                EmtInstant tick = dto.ToEmt();
                Assert.Equal(dto, EmtInstant.ParseDateTimeOffset(tick.ToStamp(14)));
                Assert.Equal(dto, EmtInstant.ParseDateTimeOffset(tick.ToStamp(18)));
                Assert.Equal(dto, EmtInstant.ParseDateTimeOffset(tick.ToMjd(14)));
                // and a tick written with 12 digits re-reads to a tick that prints the same text
                Assert.Equal(tick.ToStamp(12), EmtInstant.ParseDateTimeOffset(tick.ToStamp(12)).ToEmt().ToStamp(12));
                n++;
            }
            Assert.Equal(6209, n);
        }
    }
}
