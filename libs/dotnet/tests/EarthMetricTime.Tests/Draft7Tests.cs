using System;
using System.Globalization;
using System.Numerics;
using System.Text.Json;
using Xunit;
using Xunit.Abstractions;

namespace EarthMetricTime.Tests
{
    /// <summary>SPEC draft 7: deciday and centiday, the unit constants, durations in words (§3b) and moons (§3a) —
    /// the whole <c>units</c>, <c>duration_units</c>, <c>duration_words</c>, <c>duration_words_ok</c>,
    /// <c>duration_words_bad</c>, <c>moons</c> and <c>moons_bad</c> sections.</summary>
    public class Draft7Tests
    {
        private readonly ITestOutputHelper _out;
        public Draft7Tests(ITestOutputHelper output) => _out = output;

        private static EmtDurationUnit UnitOf(string symbol) => symbol switch
        {
            "d" => EmtDurationUnit.Days, "dd" => EmtDurationUnit.Decidays, "cd" => EmtDurationUnit.Centidays,
            "md" => EmtDurationUnit.Millidays, "ud" => EmtDurationUnit.Microdays,
            _ => throw new ArgumentException(symbol),
        };

        [Fact]
        public void Units_every_row()
        {
            var rows = Vectors.Section("units");
            Assert.Equal(5, rows.Count);
            var constants = new[] { EmtUnits.Day, EmtUnits.Deciday, EmtUnits.Centiday, EmtUnits.Milliday, EmtUnits.Microday };
            var names = new[] { "DAY", "DECIDAY", "CENTIDAY", "MILLIDAY", "MICRODAY" };
            for (int i = 0; i < rows.Count; i++)
            {
                JsonElement r = rows[i];
                Assert.Equal(names[i], r.Str("name"));
                Assert.Equal(r.Big("ns"), new BigInteger(constants[i]));
                EmtDurationUnit u = UnitOf(r.Str("symbol"));
                Assert.Equal(constants[i], EmtUnits.Nanoseconds(u));
                Assert.Equal(r.Str("symbol"), EmtUnits.Symbol(u));
                Assert.Equal(r.Big("ns"), EmtDuration.Parse("1" + r.Str("symbol")).Nanoseconds);
            }
            Assert.Equal(EmtDuration.FromNanoseconds(EmtUnits.Deciday), EmtDuration.FromDecidays(1));
            Assert.Equal(EmtDuration.FromNanoseconds(2 * EmtUnits.Centiday), EmtDuration.FromCentidays(2));
            Assert.Equal(TimeSpan.FromMinutes(14.4), EmtDuration.FromCentidays(1).ToTimeSpan());
        }

        [Fact]
        public void Duration_units_every_row()
        {
            var rows = Vectors.Section("duration_units");
            Assert.Equal(52, rows.Count);
            int checks = 0;
            foreach (JsonElement r in rows)
            {
                var d = EmtDuration.FromNanoseconds(r.Big("ns"));
                foreach ((string key, EmtDurationUnit unit, int p) in new[]
                {
                    ("dd0", EmtDurationUnit.Decidays, 0), ("dd3", EmtDurationUnit.Decidays, 3), ("dd13", EmtDurationUnit.Decidays, 13),
                    ("cd0", EmtDurationUnit.Centidays, 0), ("cd2", EmtDurationUnit.Centidays, 2), ("cd12", EmtDurationUnit.Centidays, 12),
                })
                {
                    string text = r.Str(key);
                    Assert.Equal(text, d.ToString(unit, p));
                    Assert.Equal(text, d.ToString(key, null));                        // format strings "dd3", "cd12"
                    EmtDuration back = EmtDuration.Parse(text);
                    Assert.Equal(r.Big("parsed_" + key), back.Nanoseconds);
                    Assert.Equal(text, back.ToString(unit, p));
                    checks++;
                }
            }
            Assert.Equal("0.062d", EmtDuration.Parse("0.0625d").ToString());                  // the default output is unchanged
            _out.WriteLine($"duration_units: {rows.Count} rows, {checks} format/parse checks");
        }

        [Fact]
        public void Duration_words_every_row()
        {
            var rows = Vectors.Section("duration_words");
            Assert.Equal(50, rows.Count);
            CultureInfo saved = CultureInfo.CurrentCulture;
            try
            {
                CultureInfo.CurrentCulture = CultureInfo.GetCultureInfo("de-DE");      // decimal comma culture: no effect
                foreach (JsonElement r in rows)
                {
                    var d = EmtDuration.FromNanoseconds(r.Big("ns"));
                    Assert.Equal(r.Str("auto_short"), d.ToWords());
                    Assert.Equal(r.Str("auto_formal"), d.ToWords(EmtDurationWordsStyle.Formal));
                    foreach (string unitKey in new[] { "cd0", "cd2", "dd1", "d3", "md0", "ud0" })
                    {
                        string sym = unitKey.TrimEnd('0', '1', '2', '3');
                        int p = unitKey[unitKey.Length - 1] - '0';
                        foreach ((string prefix, EmtDurationWordsStyle style) in new[] { ("short_", EmtDurationWordsStyle.Short), ("formal_", EmtDurationWordsStyle.Formal) })
                        {
                            string text = r.Str(prefix + unitKey);
                            Assert.Equal(text, d.ToWords(style, UnitOf(sym), p));
                            // reading it back gives the earliest instant of the written interval, which re-writes identically
                            EmtDuration back = EmtDuration.ParseWords(text);
                            Assert.Equal(EmtDuration.Parse(text.Substring(0, text.IndexOf(' ')) + sym), back);
                            Assert.Equal(text, back.ToWords(style, UnitOf(sym), p));
                        }
                    }
                    foreach (string key in new[] { "auto_short", "auto_formal" })
                        Assert.True(EmtDuration.TryParseWords(r.Str(key), out _), r.Str(key));
                }
            }
            finally { CultureInfo.CurrentCulture = saved; }
        }

        [Fact]
        public void Duration_words_ok_every_row()
        {
            var rows = Vectors.Section("duration_words_ok");
            Assert.Equal(19, rows.Count);
            foreach (JsonElement r in rows)
            {
                Assert.Equal(r.Big("ns"), EmtDuration.ParseWords(r.Str("input")).Nanoseconds);
                Assert.True(EmtDuration.TryParseWords(r.Str("input"), out EmtDuration d) && d.Nanoseconds == r.Big("ns"));
            }
        }

        [Fact]
        public void Duration_words_bad_every_row_rejected()
        {
            var bad = Vectors.Strings("duration_words_bad");
            Assert.Equal(24, bad.Count);
            foreach (string s in bad)
            {
                Assert.False(EmtDuration.TryParseWords(s, out _), s);
                Assert.Throws<FormatException>(() => EmtDuration.ParseWords(s));
            }
            Assert.False(EmtDuration.TryParseWords(null, out _));
            Assert.False(EmtDuration.TryParseWords("1" + new string('0', 1_000_000) + " days", out _));
            Assert.Throws<ArgumentNullException>(() => EmtDuration.ParseWords(null!));
        }

        [Fact]
        public void Duration_words_details()
        {
            Assert.Equal("2 centi", EmtDuration.FromTimeSpan(TimeSpan.FromMinutes(30)).ToWords());
            Assert.Equal("1 deci", EmtDuration.FromTimeSpan(TimeSpan.FromHours(3)).ToWords());
            Assert.Equal("1 day", EmtDuration.FromTimeSpan(TimeSpan.FromHours(36)).ToWords());
            Assert.Equal("1.5 days", EmtDuration.FromTimeSpan(TimeSpan.FromHours(36)).ToWords(precision: 1));
            Assert.Equal("1.0 days", EmtDuration.FromDays(1).ToWords(precision: 1));
            Assert.Equal("-1 deciday", EmtDuration.FromDecidays(-1).ToWords(EmtDurationWordsStyle.Formal));
            Assert.Equal("2 centidays", EmtDuration.FromCentidays(2).ToWords(EmtDurationWordsStyle.Formal));
            Assert.Throws<ArgumentOutOfRangeException>(() => EmtDuration.Zero.ToWords((EmtDurationWordsStyle)5));
            Assert.Throws<ArgumentOutOfRangeException>(() => EmtDuration.Zero.ToWords(unit: (EmtDurationUnit)9));
            Assert.Equal(EmtDuration.FromMicrodays(10), EmtDuration.ParseWords("10 micro"));
        }

        [Fact]
        public void Moons_every_row()
        {
            var rows = Vectors.Section("moons");
            Assert.Equal(377, rows.Count);
            int leap = 0;
            foreach (JsonElement r in rows)
            {
                int wy = r.Int("week_year"), day = r.Int("day");
                int? moon = r.GetProperty("moon").ValueKind == JsonValueKind.Null ? (int?)null : r.Int("moon");
                int? dom = r.GetProperty("day_of_moon").ValueKind == JsonValueKind.Null ? (int?)null : r.Int("day_of_moon");
                EmtLabels l = EmtWords.Labels(wy, day);
                Assert.True(moon == l.Moon && dom == l.DayOfMoon, $"{wy}@{day}");
                EmtInstant t = EmtInstant.FromFields(wy, day, 12345);
                Assert.True(moon == t.Moon && dom == t.DayOfMoon, $"{wy}@{day}");
                if (moon is null) leap++;
                string text = r.Str("words");
                Assert.Equal(text, EmtWords.Format(wy, day, EmtWordsStyle.Moon));
                Assert.Equal(text, t.ToWords(EmtWordsStyle.Moon));
                Assert.Equal((wy, day), EmtWords.Parse(text));
                Assert.Equal(t.StartOfDay, EmtInstant.ParseWords(text));
            }
            Assert.True(leap > 0);
            Assert.Equal("moon 13, day 11, 2026", EmtInstant.Parse("2026@346").ToWords(EmtWordsStyle.Moon));
            Assert.Equal("moon 4, day 11, 2026", EmtInstant.Parse("2026@094").ToWords(EmtWordsStyle.Moon));
            Assert.Equal("Saturday", EmtWords.Labels(2026, EmtWords.Parse("moon 7, day 13, 2026").Day).WeekdayName);
            _out.WriteLine($"moons: {rows.Count} rows ({leap} leap-week)");
        }

        [Fact]
        public void Moons_bad_every_row_rejected()
        {
            var bad = Vectors.Strings("moons_bad");
            Assert.Equal(14, bad.Count);
            foreach (string s in bad)
            {
                Assert.False(EmtWords.TryParse(s, out _, out _), s);
                Assert.Throws<FormatException>(() => EmtInstant.ParseWords(s));
            }
        }
    }
}
