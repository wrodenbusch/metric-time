using System;
using System.Globalization;
using System.Text.Json;
using Xunit;

namespace EarthMetricTime.Tests
{
    /// <summary>SPEC §3 draft 4: the optional English spoken form, against the whole <c>spoken</c> section.</summary>
    public class SpokenTests
    {
        [Fact]
        public void Spoken_every_row()
        {
            var rows = Vectors.Section("spoken");
            Assert.Equal(1000, rows.Count);
            CultureInfo saved = CultureInfo.CurrentCulture;
            try
            {
                CultureInfo.CurrentCulture = CultureInfo.GetCultureInfo("tr-TR");      // English whatever the culture
                var seen = new bool[1000];
                foreach (JsonElement r in rows)
                {
                    int md = r.Int("millidays");
                    string text = r.Str("text");
                    Assert.Equal(text, EmtInstant.SpokenTime(md));
                    // the instance method truncates to the milliday, like ToTime(3): first and last nanosecond of the milliday
                    EmtInstant start = EmtInstant.FromFields(2026, 346, md * 86_400_000_000L);
                    Assert.Equal(text, start.ToSpoken());
                    Assert.Equal(text, start.PlusNanoseconds(86_399_999_999L).ToSpoken());
                    Assert.Equal(md.ToString("000", CultureInfo.InvariantCulture) + "emt", start.ToTime());
                    seen[md] = true;
                }
                Assert.DoesNotContain(false, seen);                                     // every value 0..999 is covered
            }
            finally { CultureInfo.CurrentCulture = saved; }
        }

        [Fact]
        public void Spoken_details()
        {
            Assert.Equal("five thirty-four E M T", EmtInstant.Parse("2026@346.534").ToSpoken());
            Assert.Equal("zero hundred E M T", EmtInstant.SpokenTime(0));
            Assert.Equal("five oh five E M T", EmtInstant.SpokenTime(505));
            Assert.Equal("zero forty-one E M T", EmtInstant.SpokenTime(41));
            Assert.Equal("nine nineteen E M T", EmtInstant.SpokenTime(919));
            Assert.Throws<ArgumentOutOfRangeException>(() => EmtInstant.SpokenTime(-1));
            Assert.Throws<ArgumentOutOfRangeException>(() => EmtInstant.SpokenTime(1000));
        }
    }
}
