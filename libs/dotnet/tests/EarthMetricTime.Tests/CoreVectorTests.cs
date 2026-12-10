using System;
using System.Globalization;
using System.Linq;
using System.Numerics;
using System.Text.Json;
using Xunit;
using Xunit.Abstractions;

namespace EarthMetricTime.Tests
{
    public class CoreVectorTests
    {
        private static readonly BigInteger D = EmtCalendar.NanosecondsPerDay;
        private readonly ITestOutputHelper _out;
        public CoreVectorTests(ITestOutputHelper output) => _out = output;

        [Fact]
        public void Instants_every_row_field_for_field()
        {
            var rows = Vectors.Section("instants");
            Assert.True(rows.Count >= 6576, "expected the full vector file");
            int n = 0;
            foreach (JsonElement r in rows)
            {
                BigInteger ns = r.Big("unix_ns");
                EmtInstant t = EmtInstant.FromUnixNanoseconds(ns);
                string id = r.Str("unix_ns");
                Assert.True(ns == t.UnixNanoseconds, id);
                Assert.True(r.Int("week_year") == t.WeekYear, id);
                Assert.True(r.Int("day") == t.Day, id);
                Assert.True(r.Big("ns_of_day") == t.NanosecondOfDay, id);
                Assert.True(r.Int("weekday") == t.Weekday, id);
                Assert.True(r.Int("weekday") + 1 == t.IsoWeekday, id);
                Assert.True(r.Int("week") == t.Week, id);
                Assert.True(r.Int("week") + 1 == t.IsoWeek, id);
                Assert.True(r.Int("quarter") == t.Quarter, id);
                Assert.True(r.Bool("leap_week") == t.IsLeapWeek, id);
                Assert.True(r.Bool("long_year") == t.IsLongYear, id);
                Assert.True(r.Long("mjd_day") == t.MjdDay, id);
                Assert.Equal(r.Str("date"), t.ToDate());
                Assert.Equal(r.Str("date"), t.ToStamp(0));
                Assert.Equal(r.Str("stamp3"), t.ToStamp(3));
                Assert.Equal(r.Str("stamp5"), t.ToStamp(5));
                Assert.Equal(r.Str("stamp5"), t.ToStamp());
                Assert.Equal(r.Str("stamp5"), t.ToString());
                Assert.Equal(r.Str("stamp9"), t.ToStamp(9));
                Assert.Equal(r.Str("restricted3"), t.ToRestricted(3));
                Assert.Equal(r.Str("url3"), t.ToUrl(3));
                Assert.Equal(r.Str("short3"), t.ToShort(3));
                Assert.Equal(r.Str("short3"), t.ToShort());
                Assert.Equal(r.Str("time3"), t.ToTime(3));
                Assert.Equal(r.Str("time3"), t.ToTime());
                Assert.Equal(r.Str("time5"), t.ToTime(5));
                Assert.Equal(r.Str("clock3"), t.ToClock(3));
                Assert.Equal(r.Str("clock3"), t.ToClock());
                Assert.Equal(r.Str("clock5"), t.ToClock(5));
                Assert.Equal(r.Str("mjd0"), t.ToMjd(0));
                Assert.Equal(r.Str("mjd3"), t.ToMjd(3));
                Assert.Equal(r.Str("mjd5"), t.ToMjd(5));
                Assert.Equal(r.Str("mjd5"), t.ToMjd());
                // IFormattable spellings of the same forms
                Assert.Equal(r.Str("stamp3"), t.ToString("S3", null));
                Assert.Equal(r.Str("stamp5"), $"{t}");
                Assert.Equal(r.Str("stamp9"), $"{t:S9}");
                Assert.Equal(r.Str("date"), $"{t:D}");
                Assert.Equal(r.Str("restricted3"), $"{t:R3}");
                Assert.Equal(r.Str("url3"), $"{t:U3}");
                Assert.Equal(r.Str("short3"), $"{t:X}");
                Assert.Equal(r.Str("time5"), $"{t:T5}");
                Assert.Equal(r.Str("clock5"), $"{t:C5}");
                Assert.Equal(r.Str("mjd0"), $"{t:M0}");
                n++;
            }
            _out.WriteLine($"instants rows checked field-for-field: {n} of {rows.Count}, skipped 0");
        }

        [Fact]
        public void Instants_reverse_conversions_and_parse_invariant()
        {
            int n = 0;
            foreach (JsonElement r in Vectors.Section("instants"))
            {
                BigInteger ns = r.Big("unix_ns");
                EmtInstant t = EmtInstant.FromUnixNanoseconds(ns);
                Assert.Equal(t, EmtInstant.FromFields(r.Int("week_year"), r.Int("day"), (long)r.Big("ns_of_day")));
                Assert.Equal(t, EmtInstant.FromMjdDay(r.Long("mjd_day"), (long)r.Big("ns_of_day")));
                Assert.Equal(t, EmtInstant.FromUnixDay(t.UnixDay, t.NanosecondOfDay));
                if (ns >= long.MinValue && ns <= long.MaxValue)
                {
                    Assert.Equal(t, EmtInstant.FromUnixNanoseconds((long)ns));
                    Assert.Equal((long)ns, t.ToUnixNanosecondsInt64());
                }
                else Assert.Throws<OverflowException>(() => t.ToUnixNanosecondsInt64());

                // parse(format(t, p)) <= t < parse(format(t, p)) + 10^-p day, for every parseable form
                foreach ((string key, int p) in new[] { ("date", 0), ("stamp3", 3), ("stamp5", 5), ("stamp9", 9), ("restricted3", 3), ("mjd0", 0), ("mjd3", 3), ("mjd5", 5) })
                {
                    BigInteger back = EmtInstant.Parse(r.Str(key)).UnixNanoseconds;
                    Assert.True(back <= ns, r.Str(key));
                    Assert.True(ns < back + D / BigInteger.Pow(10, p) + 1, r.Str(key));
                }
                Assert.Equal(EmtInstant.Parse(r.Str("stamp3")), EmtInstant.ParseUrl(r.Str("url3")));
                Assert.False(EmtInstant.TryParse(r.Str("short3"), out _));
                Assert.False(EmtInstant.TryParse(r.Str("clock3"), out _));
                Assert.False(EmtInstant.TryParse(r.Str("time3"), out _));
                long tod = EmtInstant.ParseTimeOfDay(r.Str("time5"));
                Assert.True(tod <= t.NanosecondOfDay && t.NanosecondOfDay < tod + 864_000_000L);
                Assert.Equal(r.Str("time5"), EmtInstant.FormatTimeOfDay(t.NanosecondOfDay, 5));
                n++;
            }
            _out.WriteLine($"instants rows reverse-checked: {n}");
        }

        [Fact]
        public void Parse_ok()
        {
            var rows = Vectors.Section("parse_ok");
            foreach (JsonElement r in rows)
            {
                Assert.True(r.Big("unix_ns") == EmtInstant.Parse(r.Str("input")).UnixNanoseconds, r.Str("input"));
                Assert.True(EmtInstant.TryParse(r.Str("input"), out EmtInstant t) && t.UnixNanoseconds == r.Big("unix_ns"));
            }
            _out.WriteLine($"parse_ok: {rows.Count}");
            Assert.NotEmpty(rows);
        }

        [Fact]
        public void Parse_bad_is_rejected()
        {
            var rows = Vectors.Strings("parse_bad");
            foreach (string s in rows)
            {
                Assert.False(EmtInstant.TryParse(s, out _), "accepted: [" + s + "]");
                Assert.Throws<FormatException>(() => EmtInstant.Parse(s));
            }
            _out.WriteLine($"parse_bad: {rows.Count}");
            Assert.NotEmpty(rows);
            Assert.Throws<ArgumentNullException>(() => EmtInstant.Parse(null!));
            Assert.False(EmtInstant.TryParse(null, out _));
        }

        [Fact]
        public void Parse_url_ok()
        {
            var rows = Vectors.Section("parse_url_ok");
            foreach (JsonElement r in rows)
                Assert.True(r.Big("unix_ns") == EmtInstant.ParseUrl(r.Str("input")).UnixNanoseconds, r.Str("input"));
            _out.WriteLine($"parse_url_ok: {rows.Count}");
            Assert.NotEmpty(rows);
            Assert.False(EmtInstant.TryParseUrl("2026%40346%40.534", out _));
            Assert.False(EmtInstant.TryParseUrl("2026%2540346", out _));
        }

        [Fact]
        public void Time_ok()
        {
            var rows = Vectors.Section("time_ok");
            foreach (JsonElement r in rows)
                Assert.True(r.Big("ns_of_day") == EmtInstant.ParseTimeOfDay(r.Str("input")), r.Str("input"));
            _out.WriteLine($"time_ok: {rows.Count}");
            Assert.NotEmpty(rows);
        }

        [Fact]
        public void Time_bad_is_rejected()
        {
            var rows = Vectors.Strings("time_bad");
            foreach (string s in rows)
            {
                Assert.False(EmtInstant.TryParseTimeOfDay(s, out _), "accepted: [" + s + "]");
                Assert.Throws<FormatException>(() => EmtInstant.ParseTimeOfDay(s));
            }
            _out.WriteLine($"time_bad: {rows.Count}");
            Assert.NotEmpty(rows);
        }

        [Fact]
        public void Years()
        {
            var rows = Vectors.Section("years");
            foreach (JsonElement r in rows)
            {
                int y = r.Int("week_year");
                Assert.Equal(r.Long("start_unix_day"), EmtCalendar.YearStartUnixDay(y));
                Assert.Equal(r.Int("length"), EmtCalendar.YearLength(y));
                Assert.Equal(r.Int("length") == 371, EmtCalendar.IsLongYear(y));
                EmtInstant first = EmtInstant.FromFields(y, 0);
                Assert.Equal(0, first.Weekday);
                Assert.Equal(y, first.WeekYear);
                EmtInstant last = EmtInstant.FromFields(y, r.Int("length") - 1, EmtCalendar.NanosecondsPerDay - 1);
                Assert.Equal(y, last.WeekYear);
                Assert.Equal(y + 1, last.PlusNanoseconds(1).WeekYear);
                Assert.Equal(0, last.PlusNanoseconds(1).Day);
                Assert.Throws<ArgumentOutOfRangeException>(() => EmtInstant.FromFields(y, r.Int("length")));
            }
            _out.WriteLine($"years: {rows.Count}");
            Assert.NotEmpty(rows);
            Assert.Equal(71, Enumerable.Range(2000, 400).Count(EmtCalendar.IsLongYear));
        }

        [Fact]
        public void Plus_years()
        {
            var rows = Vectors.Section("plus_years");
            foreach (JsonElement r in rows)
            {
                EmtInstant start = EmtInstant.FromFields(r.Int("week_year"), r.Int("day"), 46_137_600_000_000L);
                EmtInstant result = start.PlusYears(r.Int("years"));
                Assert.Equal(r.Int("result_week_year"), result.WeekYear);
                Assert.Equal(r.Int("result_day"), result.Day);
                Assert.Equal(start.NanosecondOfDay, result.NanosecondOfDay);
                Assert.Equal(result, start.PlusYears(r.Int("years"), YearOverflow.Clamp));
                if (r.Bool("clamped"))
                    Assert.Throws<ArgumentOutOfRangeException>(() => start.PlusYears(r.Int("years"), YearOverflow.Throw));
                else
                    Assert.Equal(result, start.PlusYears(r.Int("years"), YearOverflow.Throw));
            }
            _out.WriteLine($"plus_years: {rows.Count}");
            Assert.NotEmpty(rows);
        }

        [Fact]
        public void Durations()
        {
            var rows = Vectors.Section("durations");
            foreach (JsonElement r in rows)
            {
                EmtDuration d = EmtDuration.FromNanoseconds(r.Big("ns"));
                Assert.Equal(r.Str("d3"), d.ToString(EmtDurationUnit.Days, 3));
                Assert.Equal(r.Str("d3"), d.ToString());
                Assert.Equal(r.Str("d6"), d.ToString(EmtDurationUnit.Days, 6));
                Assert.Equal(r.Str("md1"), d.ToString(EmtDurationUnit.Millidays, 1));
                Assert.Equal(r.Str("md0"), d.ToString(EmtDurationUnit.Millidays, 0));
                Assert.Equal(r.Str("ud0"), d.ToString(EmtDurationUnit.Microdays, 0));
                Assert.Equal(r.Str("d6"), $"{d:d6}");
                Assert.Equal(r.Str("md1"), $"{d:md1}");
                Assert.Equal(r.Str("ud0"), $"{d:ud0}");
                Assert.Equal(d, EmtDuration.FromNanoseconds((long)r.Big("ns")));
            }
            _out.WriteLine($"durations: {rows.Count}");
            Assert.NotEmpty(rows);
        }

        [Fact]
        public void Arithmetic()
        {
            EmtInstant t = EmtInstant.Parse("2026@346.534");
            Assert.Equal("2026@347.534", t.PlusDays(1).ToStamp(3));
            Assert.Equal("2026@353.534", t.PlusWeeks(1).ToStamp(3));
            Assert.Equal("2026@345.534", t.PlusDays(-1).ToStamp(3));
            Assert.Equal("2027@003.534", t.PlusDays(28).ToStamp(3));        // 2026 is long: days 0-370
            Assert.Equal("2026@346.596", (t + EmtDuration.FromMillidays(62)).ToStamp(3));
            Assert.Equal("2026@346.534", (t + EmtDuration.FromMillidays(62) - EmtDuration.FromMillidays(62)).ToStamp(3));
            Assert.Equal("2026@346.59650", (t + TimeSpan.FromMinutes(90)).ToStamp(5));
            Assert.Equal(t, t + TimeSpan.FromMinutes(90) - TimeSpan.FromMinutes(90));
            Assert.Equal(EmtDuration.FromDays(1), t.PlusDays(1) - t);
            Assert.Equal(EmtDuration.FromDays(-1), t - t.PlusDays(1));
            Assert.Equal(t.PlusNanoseconds(-1), t - EmtDuration.FromNanoseconds(1));
            Assert.Equal(EmtInstant.UnixEpoch.PlusNanoseconds(-1), EmtInstant.FromUnixNanoseconds(-1L));
            Assert.Equal(EmtCalendar.NanosecondsPerDay - 1, EmtInstant.FromUnixNanoseconds(-1L).NanosecondOfDay);
            Assert.Equal(-1, EmtInstant.FromUnixNanoseconds(-1L).UnixDay);
            Assert.Equal(t, t.PlusNanoseconds(long.MaxValue).PlusNanoseconds(long.MinValue).PlusNanoseconds(1));
            Assert.Equal(EmtDuration.FromMicrodays(1_000_000), EmtDuration.FromDays(1));
            Assert.Equal(EmtDuration.FromMillidays(7000), EmtDuration.FromWeeks(1));
            Assert.True(t < t.PlusNanoseconds(1) && t.PlusNanoseconds(1) > t && t <= t.StartOfDay.PlusNanoseconds(t.NanosecondOfDay) && t >= EmtInstant.Parse("2026@346.534") && t != t.PlusDays(1));
            Assert.Equal(0, t.CompareTo(EmtInstant.Parse("2026emt346.534")));
            Assert.Equal(t.GetHashCode(), EmtInstant.Parse("mjd61384.534").GetHashCode());
            Assert.Equal("2026@346.00000", t.StartOfDay.ToStamp());
            Assert.Equal(534, t.Milliday);
            (int wy, int day, long ns) = t;
            Assert.Equal((2026, 346, 46_137_600_000_000L), (wy, day, ns));
            Assert.Equal("1970@003.00000", default(EmtInstant).ToStamp());
            Assert.Equal("2026@368", EmtInstant.FromUnixSeconds(1798761600).ToDate());   // 1 January 2027
            Assert.Equal("-999999999@000", EmtInstant.MinValue.ToDate());
            Assert.Equal(999999999, EmtInstant.MaxValue.WeekYear);
            Assert.Throws<ArgumentOutOfRangeException>(() => EmtInstant.MaxValue.PlusNanoseconds(1));
            Assert.Throws<ArgumentOutOfRangeException>(() => EmtInstant.MinValue.PlusNanoseconds(-1));
            Assert.Equal(EmtInstant.MaxValue, EmtInstant.Parse(EmtInstant.MaxValue.ToDate()).PlusNanoseconds(EmtCalendar.NanosecondsPerDay - 1));
            Assert.False(EmtInstant.TryParse("1000000000@000", out _));
        }

        [Fact]
        public void Precision_limits_and_format_strings()
        {
            EmtInstant t = EmtInstant.Parse("2026@346.534");
            Assert.Equal("2026@346.534000000000000000", t.ToStamp(18));
            Assert.Throws<ArgumentOutOfRangeException>(() => t.ToStamp(19));
            Assert.Throws<ArgumentOutOfRangeException>(() => t.ToStamp(-1));
            Assert.Throws<ArgumentOutOfRangeException>(() => t.ToTime(2));
            Assert.Throws<ArgumentOutOfRangeException>(() => t.ToClock(0));
            Assert.Equal("@346", t.ToShort(0));
            Assert.Equal("mjd61384.534000000000000000", t.ToMjd(18));
            Assert.Equal("534.000000000000000emt", t.ToTime(18));
            Assert.Equal(t.ToStamp(), t.ToString("G", null));
            Assert.Equal(t.ToStamp(), t.ToString(null, null));
            Assert.Equal(t.ToStamp(), t.ToString("S", CultureInfo.GetCultureInfo("fr-FR")));
            foreach (string bad in new[] { "s", "Q", "S19", "T2", "C0", "D3", "S-1", "S 3", "S３", "yyyy" })
                Assert.Throws<FormatException>(() => t.ToString(bad, null));
            Assert.Throws<FormatException>(() => EmtDuration.Zero.ToString("h", null));
#if !EMT_NETSTANDARD_ASSET
            Span<char> buffer = stackalloc char[32];
            Assert.True(t.TryFormat(buffer, out int written, "S3", null));
            Assert.Equal("2026@346.534", buffer.Slice(0, written).ToString());
            Assert.False(t.TryFormat(buffer.Slice(0, 5), out written, default, null));
            Assert.Equal(0, written);
            Assert.Equal(t, Generic<EmtInstant>("2026@346.534"));
            Assert.False(EmtInstant.TryParse("2026@346.534 ", CultureInfo.InvariantCulture, out _));
#endif
        }

#if !EMT_NETSTANDARD_ASSET
        private static T Generic<T>(string s) where T : IParsable<T> => T.Parse(s, null);
#endif

        [Fact]
        public void Culture_never_changes_output_or_parsing()
        {
            CultureInfo saved = CultureInfo.CurrentCulture;
            try
            {
                foreach (string name in new[] { "de-DE", "fr-FR", "ar-SA", "fa-IR", "th-TH", "tr-TR", "hi-IN", "sv-SE" })
                {
                    CultureInfo.CurrentCulture = CultureInfo.GetCultureInfo(name);
                    foreach (JsonElement r in Vectors.Section("instants").Where((_, i) => i % 97 == 0))
                    {
                        EmtInstant t = EmtInstant.FromUnixNanoseconds(r.Big("unix_ns"));
                        Assert.Equal(r.Str("stamp9"), t.ToStamp(9));
                        Assert.Equal(r.Str("stamp5"), string.Format(CultureInfo.CurrentCulture, "{0}", t));
                        Assert.Equal(r.Str("mjd5"), t.ToMjd());
                        Assert.Equal(r.Str("time5"), t.ToTime(5));
                        Assert.True(EmtInstant.TryParse(r.Str("stamp9"), out EmtInstant back) && back <= t);
                        Assert.Equal(EmtInstant.Parse(r.Str("mjd5")).ToMjd(), r.Str("mjd5"));
                    }
                    foreach (JsonElement r in Vectors.Section("durations"))
                        Assert.Equal(r.Str("md1"), EmtDuration.FromNanoseconds(r.Big("ns")).ToString(EmtDurationUnit.Millidays, 1));
                    foreach (string s in Vectors.Strings("parse_bad"))
                        Assert.False(EmtInstant.TryParse(s, out _), name + " accepted: [" + s + "]");
                }
            }
            finally { CultureInfo.CurrentCulture = saved; }
        }
    }
}
