using System;
using System.Globalization;
using System.Text.Json;
using Xunit;
using Xunit.Abstractions;

namespace EarthMetricTime.Tests
{
    /// <summary>SPEC §3a (draft 6): display labels, dates in words, strict reading, recurrences — the whole
    /// <c>words</c>, <c>words_bad</c>, <c>recur_quarter</c>, <c>recur_year</c> and <c>next_quarterly</c> sections.</summary>
    public class WordsAndRecurrenceTests
    {
        private readonly ITestOutputHelper _out;
        public WordsAndRecurrenceTests(ITestOutputHelper output) => _out = output;

        private static int? NullableInt(JsonElement r, string name) =>
            r.GetProperty(name).ValueKind == JsonValueKind.Null ? (int?)null : r.Int(name);

        [Fact]
        public void Words_every_row()
        {
            var rows = Vectors.Section("words");
            Assert.Equal(377, rows.Count);
            CultureInfo saved = CultureInfo.CurrentCulture;
            int leap = 0;
            try
            {
                CultureInfo.CurrentCulture = CultureInfo.GetCultureInfo("ar-SA");       // English whatever the culture
                foreach (JsonElement r in rows)
                {
                    int wy = r.Int("week_year");
                    string dayText = r.Str("day");
                    int day = int.Parse(dayText.Substring(dayText.Length - 3), CultureInfo.InvariantCulture);
                    string id = dayText;

                    EmtLabels l = EmtWords.Labels(wy, day);
                    Assert.True(r.Int("iso_week") == l.IsoWeek, id);
                    Assert.True(r.Int("iso_weekday") == l.IsoWeekday, id);
                    Assert.True(NullableInt(r, "quarter_number") == l.QuarterNumber, id);
                    Assert.True(NullableInt(r, "week_of_quarter") == l.WeekOfQuarter, id);
                    Assert.Equal(r.Str("weekday_name"), l.WeekdayName);
                    Assert.True(r.Bool("leap_week") == l.IsLeapWeek, id);
                    if (l.IsLeapWeek) leap++;

                    // the same labels from an instant anywhere in that day
                    EmtInstant t = EmtInstant.FromFields(wy, day, EmtCalendar.NanosecondsPerDay - 1);
                    Assert.Equal(l, t.Labels);
                    Assert.True(t.QuarterNumber == l.QuarterNumber && t.WeekOfQuarter == l.WeekOfQuarter, id);
                    Assert.Equal(l.WeekdayName, t.WeekdayName);
                    Assert.True(t.IsoWeek == l.IsoWeek && t.IsoWeekday == l.IsoWeekday && t.IsLeapWeek == l.IsLeapWeek, id);

                    foreach ((string key, EmtWordsStyle style) in new[]
                    {
                        ("day", EmtWordsStyle.Day), ("quarter", EmtWordsStyle.Quarter), ("season", EmtWordsStyle.Season),
                        ("year", EmtWordsStyle.NthOfWeekYear), ("week", EmtWordsStyle.Week), ("display", EmtWordsStyle.Display),
                    })
                    {
                        string text = r.Str(key);
                        Assert.Equal(text, EmtWords.Format(wy, day, style));
                        Assert.Equal(text, t.ToWords(style));
                        if (style == EmtWordsStyle.Display)
                        {
                            Assert.Equal(text, l.ToString());
                            Assert.False(EmtWords.TryParse(text, out _, out _));            // carries no year: never read
                            continue;
                        }
                        Assert.Equal((wy, day), EmtWords.Parse(text));
                        Assert.True(EmtWords.TryParse(text, out int py, out int pd) && py == wy && pd == day, text);
                        Assert.Equal(t.StartOfDay, EmtInstant.ParseWords(text));
                    }
                    Assert.Equal(r.Str("quarter"), t.ToWords());                           // the default style
                    string season = r.Str("season");
                    if (season.Contains(" of Fall "))
                        Assert.Equal((wy, day), EmtWords.Parse(season.Replace(" of Fall ", " of Autumn ")));
                }
            }
            finally { CultureInfo.CurrentCulture = saved; }
            Assert.True(leap > 0);
            _out.WriteLine($"words rows checked: {rows.Count} (leap-week rows {leap}), 5 written styles parsed back + display");
        }

        [Fact]
        public void Words_bad_every_row_rejected()
        {
            var bad = Vectors.Strings("words_bad");
            Assert.Equal(17, bad.Count);
            foreach (string s in bad)
            {
                Assert.False(EmtWords.TryParse(s, out _, out _), s);
                Assert.False(EmtInstant.TryParseWords(s, out _), s);
                Assert.Throws<FormatException>(() => EmtWords.Parse(s));
                Assert.Throws<FormatException>(() => EmtInstant.ParseWords(s));
            }
        }

        [Fact]
        public void Words_details()
        {
            Assert.Equal("the 11th Thursday of Q4 2026", EmtInstant.Parse("2026@346.534").ToWords());
            Assert.Equal("Thursday · week 50 · Q4", EmtInstant.Parse("2026@346.534").ToWords(EmtWordsStyle.Display));
            Assert.Equal((2026, 94), EmtWords.Parse("the 1st Thursday of Spring 2026"));
            Assert.Equal("-0001 day 000", EmtWords.Format(-1, 0, EmtWordsStyle.Day));
            Assert.Equal((-1, 0), EmtWords.Parse("-0001 day 000"));
            Assert.Equal((12345, 3), EmtWords.Parse("12345 day 003"));
            foreach (string? s in new[]
            {
                null, "", "the 1st Thursday of Q1 2026\n", "the 1st Thursday of Q1 ２０２６", "the 01st Thursday of Q1 2026",
                "the 13th Monday of Q1 1000000000", "the 1st Monday of 2026 ", "leap Thursday 2026x", "Thursday of week 54, 2026",
                "the 21th Monday of 2026", "the 112th Monday of 2026", "the 2nd Monday of Q0 2026", "-00001 day 000",
                "2026 day -01", "leap thursday 2026", "the 11th Thursday of Q4 " + new string('1', 100_000),
            })
                Assert.False(EmtWords.TryParse(s, out _, out _), s ?? "(null)");
            Assert.Throws<ArgumentNullException>(() => EmtWords.Parse(null!));
            Assert.Equal(new[] { "0th", "1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "20th", "21st", "101st", "111th", "112th" },
                Array.ConvertAll(new[] { 0, 1, 2, 3, 4, 11, 12, 13, 20, 21, 101, 111, 112 }, EmtWords.Ordinal));
            Assert.Throws<ArgumentOutOfRangeException>(() => EmtWords.Ordinal(-1));
            Assert.Throws<ArgumentOutOfRangeException>(() => EmtWords.Format(2025, 364));
            Assert.Throws<ArgumentOutOfRangeException>(() => EmtWords.Format(2026, 0, (EmtWordsStyle)9));
            Assert.Throws<ArgumentOutOfRangeException>(() => EmtWords.Labels(2026, -1));
        }

        [Fact]
        public void Recur_quarter_every_row()
        {
            var rows = Vectors.Section("recur_quarter");
            Assert.Equal(60, rows.Count);
            foreach (JsonElement r in rows)
                Assert.Equal(r.Int("day"), EmtCalendar.NthWeekdayOfQuarter(r.Int("week_year"), r.Int("quarter_number"), r.Int("n"), r.Int("iso_weekday")));
            foreach ((int q, int n, int wd) in new[] { (0, 1, 1), (5, 1, 1), (1, 0, 1), (1, 14, 1), (1, -14, 1), (1, 1, 0), (1, 1, 8) })
                Assert.Throws<ArgumentOutOfRangeException>(() => EmtCalendar.NthWeekdayOfQuarter(2026, q, n, wd));
            Assert.Equal(new[] { 14, 105, 196, 287 }, Array.ConvertAll(new[] { 1, 2, 3, 4 }, q => EmtCalendar.NthWeekdayOfQuarter(2026, q, 3, 1)));
            Assert.Equal(EmtCalendar.NthWeekdayOfQuarter(2026, 2, 13, 5), EmtCalendar.NthWeekdayOfQuarter(2026, 2, -1, 5));
        }

        [Fact]
        public void Recur_year_every_row()
        {
            var rows = Vectors.Section("recur_year");
            Assert.Equal(25, rows.Count);
            foreach (JsonElement r in rows)
                Assert.Equal(r.Int("day"), EmtCalendar.NthWeekdayOfYear(r.Int("week_year"), r.Int("n"), r.Int("iso_weekday")));
            Assert.Throws<ArgumentOutOfRangeException>(() => EmtCalendar.NthWeekdayOfYear(2025, 53, 1));   // short year
            Assert.Throws<ArgumentOutOfRangeException>(() => EmtCalendar.NthWeekdayOfYear(2025, -53, 1));
            Assert.Equal(367, EmtCalendar.NthWeekdayOfYear(2026, 53, 4));
            Assert.Throws<ArgumentOutOfRangeException>(() => EmtCalendar.NthWeekdayOfYear(2026, 0, 1));
            Assert.Throws<ArgumentOutOfRangeException>(() => EmtCalendar.NthWeekdayOfYear(2026, 1, 8));
        }

        [Fact]
        public void Next_quarterly_every_row()
        {
            var rows = Vectors.Section("next_quarterly");
            Assert.Equal(60, rows.Count);
            foreach (JsonElement r in rows)
            {
                EmtInstant after = EmtInstant.FromUnixNanoseconds(r.Big("after_unix_ns"));
                EmtInstant next = after.NextQuarterly(r.Int("n"), r.Int("iso_weekday"));
                Assert.Equal(r.Big("next_unix_ns"), next.UnixNanoseconds);
                Assert.True(next > after && next.NanosecondOfDay == 0);
            }
            // strictly after: at 00:00 of an occurrence the next one is a quarter later
            EmtInstant third = EmtInstant.FromFields(2026, 14);
            Assert.Equal(EmtInstant.FromFields(2026, 105), third.NextQuarterly(3, 1));
            Assert.Equal(third, third.PlusNanoseconds(-1).NextQuarterly(3, 1));
            Assert.Equal(EmtInstant.FromFields(2027, 14), EmtInstant.FromFields(2026, 300).NextQuarterly(3, 1));
            Assert.Throws<ArgumentOutOfRangeException>(() => third.NextQuarterly(0, 1));
            Assert.Throws<OverflowException>(() => EmtInstant.MaxValue.NextQuarterly(1, 1));
        }
    }
}
