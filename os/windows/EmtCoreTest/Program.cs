// Runs EmtCore.cs and ClockPlan.cs against the FULL vectors/vectors.json.
// usage: dotnet run --project os/windows/EmtCoreTest -- vectors/vectors.json

using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Numerics;
using System.Text.Json;

namespace EmtTray
{
    internal static class CoreTest
    {
        private static int checks, failures;

        private static void Check(bool ok, string what)
        {
            checks++;
            if (ok) return;
            failures++;
            if (failures <= 20) Console.Error.WriteLine("FAIL " + what);
        }

        private static void Eq(string got, string? want, string what) => Check(string.Equals(got, want, StringComparison.Ordinal), $"{what}: got {got}, want {want}");

        private static BigInteger Big(JsonElement e) =>
            e.ValueKind == JsonValueKind.String ? BigInteger.Parse(e.GetString()!, CultureInfo.InvariantCulture) : new BigInteger(e.GetInt64());

        private static bool Throws<T>(Action a) where T : Exception
        {
            try { a(); } catch (T) { return true; }
            return false;
        }

        private static int Main(string[] args)
        {
            string path = args.Length > 0 ? args[0] : "vectors/vectors.json";
            using JsonDocument doc = JsonDocument.Parse(File.ReadAllBytes(path));
            JsonElement v = doc.RootElement;
            var counts = new List<string>();
            int n, inRange = 0, outOfRange = 0;

            n = 0;
            foreach (JsonElement r in v.GetProperty("instants").EnumerateArray())
            {
                n++;
                BigInteger ns = Big(r.GetProperty("unix_ns"));
                string id = ns.ToString(CultureInfo.InvariantCulture);
                EmtFields f = EmtCore.FromUnixNs(ns);
                Check(f.WeekYear == Big(r.GetProperty("week_year")), id + " week_year");
                Check(f.Day == r.GetProperty("day").GetInt32(), id + " day");
                Check(f.NsOfDay == (long)Big(r.GetProperty("ns_of_day")), id + " ns_of_day");
                Check(f.Weekday == r.GetProperty("weekday").GetInt32(), id + " weekday");
                Check(f.Week == r.GetProperty("week").GetInt32(), id + " week");
                Check(f.Quarter == r.GetProperty("quarter").GetInt32(), id + " quarter");
                Check(f.LeapWeek == r.GetProperty("leap_week").GetBoolean(), id + " leap_week");
                Check(f.LongYear == r.GetProperty("long_year").GetBoolean(), id + " long_year");
                Check(f.MjdDay == Big(r.GetProperty("mjd_day")), id + " mjd_day");
                Check(EmtCore.ToUnixNs(f.WeekYear, f.Day, f.NsOfDay) == ns, id + " fields -> ns");
                string S(string k) => r.GetProperty(k).GetString()!;
                Eq(EmtCore.FormatStamp(ns, 0), S("date"), id + " date");
                Eq(EmtCore.FormatStamp(ns, 3), S("stamp3"), id + " stamp3");
                Eq(EmtCore.FormatStamp(ns), S("stamp5"), id + " stamp5");
                Eq(EmtCore.FormatStamp(ns, 9), S("stamp9"), id + " stamp9");
                Eq(EmtCore.FormatRestricted(ns, 3), S("restricted3"), id + " restricted3");
                Eq(EmtCore.FormatUrl(ns, 3), S("url3"), id + " url3");
                Eq(EmtCore.FormatShort(ns), S("short3"), id + " short3");
                Eq(EmtCore.FormatTime(ns), S("time3"), id + " time3");
                Eq(EmtCore.FormatTime(ns, 5), S("time5"), id + " time5");
                Eq(EmtCore.FormatClock(ns), S("clock3"), id + " clock3");
                Eq(EmtCore.FormatClock(ns, 5), S("clock5"), id + " clock5");
                Eq(EmtCore.FormatMjd(ns, 0), S("mjd0"), id + " mjd0");
                Eq(EmtCore.FormatMjd(ns, 3), S("mjd3"), id + " mjd3");
                Eq(EmtCore.FormatMjd(ns), S("mjd5"), id + " mjd5");
                // parse(format(t, p)) <= t < parse(format(t, p)) + 10^-p day
                BigInteger p9 = EmtCore.Parse(S("stamp9"));
                Check(p9 <= ns && ns < p9 + 86400, id + " stamp9 round trip");
                BigInteger pu = EmtCore.ParseUrl(S("url3"));
                Check(pu <= ns && ns < pu + 86_400_000_000, id + " url3 round trip");
                BigInteger pm = EmtCore.Parse(S("mjd5"));
                Check(pm <= ns && ns < pm + 864_000_000, id + " mjd5 round trip");
                // DateTimeOffset adapter, where the platform type can hold the instant (100 ns ticks)
                DateTimeOffset dto;
                try { dto = EmtCore.ToDateTimeOffset(ns); }
                catch (ArgumentOutOfRangeException) { outOfRange++; continue; }
                inRange++;
                BigInteger back = EmtCore.ToUnixNs(dto);
                Check(back <= ns && ns - back < 100, id + " DateTimeOffset floor");
                Eq(EmtCore.FormatStamp(back, 9), S("stamp9"), id + " DateTimeOffset stamp9");
                Check(EmtCore.ToUnixNs(dto.UtcDateTime) == back, id + " DateTime");
            }
            counts.Add($"instants {n} (DateTimeOffset adapter on {inRange}; {outOfRange} outside years 0001-9999 skipped for that adapter only)");

            n = 0;
            foreach (JsonElement c in v.GetProperty("parse_ok").EnumerateArray())
            {
                n++;
                string s = c.GetProperty("input").GetString()!;
                Check(!Throws<Exception>(() => EmtCore.Parse(s)) && EmtCore.Parse(s) == Big(c.GetProperty("unix_ns")), "parse_ok " + s);
            }
            counts.Add($"parse_ok {n}");

            n = 0;
            foreach (JsonElement c in v.GetProperty("parse_bad").EnumerateArray())
            {
                n++;
                string s = c.GetString()!;
                Check(Throws<FormatException>(() => EmtCore.Parse(s)), "parse_bad accepted: '" + s + "'");
            }
            counts.Add($"parse_bad {n}");

            n = 0;
            foreach (JsonElement c in v.GetProperty("parse_url_ok").EnumerateArray())
            {
                n++;
                string s = c.GetProperty("input").GetString()!;
                Check(EmtCore.ParseUrl(s) == Big(c.GetProperty("unix_ns")), "parse_url_ok " + s);
            }
            counts.Add($"parse_url_ok {n}");

            n = 0;
            foreach (JsonElement c in v.GetProperty("time_ok").EnumerateArray())
            {
                n++;
                string s = c.GetProperty("input").GetString()!;
                Check(EmtCore.IsTime(s) && EmtCore.ParseTime(s) == (long)Big(c.GetProperty("ns_of_day")), "time_ok " + s);
            }
            counts.Add($"time_ok {n}");

            n = 0;
            foreach (JsonElement c in v.GetProperty("time_bad").EnumerateArray())
            {
                n++;
                string s = c.GetString()!;
                Check(!EmtCore.IsTime(s) && Throws<FormatException>(() => EmtCore.ParseTime(s)), "time_bad accepted: '" + s + "'");
            }
            counts.Add($"time_bad {n}");

            n = 0;
            foreach (JsonElement c in v.GetProperty("years").EnumerateArray())
            {
                n++;
                BigInteger y = Big(c.GetProperty("week_year"));
                Check(EmtCore.WeekYearStart(y) == Big(c.GetProperty("start_unix_day")), $"years {y} start");
                Check(EmtCore.WeekYearLength(y) == c.GetProperty("length").GetInt32(), $"years {y} length");
            }
            counts.Add($"years {n}");

            n = 0;
            foreach (JsonElement c in v.GetProperty("plus_years").EnumerateArray())
            {
                n++;
                BigInteger y = Big(c.GetProperty("week_year"));
                int d = c.GetProperty("day").GetInt32();
                BigInteger k = Big(c.GetProperty("years"));
                bool clamped = c.GetProperty("clamped").GetBoolean();
                var r = EmtCore.PlusWeekYears(y, d, k);
                Check(r.WeekYear == Big(c.GetProperty("result_week_year")) && r.Day == c.GetProperty("result_day").GetInt32() && r.Clamped == clamped, $"plus_years {y} {d} {k}");
                Check(Throws<ArgumentOutOfRangeException>(() => EmtCore.PlusWeekYears(y, d, k, clamp: false)) == clamped, $"plus_years strict {y} {d} {k}");
            }
            counts.Add($"plus_years {n}");

            n = 0;
            foreach (JsonElement c in v.GetProperty("durations").EnumerateArray())
            {
                n++;
                BigInteger ns = Big(c.GetProperty("ns"));
                string S(string k) => c.GetProperty(k).GetString()!;
                Eq(EmtCore.FormatDuration(ns, "d", 3), S("d3"), $"duration {ns} d3");
                Eq(EmtCore.FormatDuration(ns, "d", 6), S("d6"), $"duration {ns} d6");
                Eq(EmtCore.FormatDuration(ns, "md", 1), S("md1"), $"duration {ns} md1");
                Eq(EmtCore.FormatDuration(ns, "md", 0), S("md0"), $"duration {ns} md0");
                Eq(EmtCore.FormatDuration(ns, "ud", 0), S("ud0"), $"duration {ns} ud0");
            }
            counts.Add($"durations {n}");

            n = 0;
            foreach (JsonElement c in v.GetProperty("roundtrip").EnumerateArray())
            {
                n++;
                string S(string k) => c.GetProperty(k).GetString()!;
                BigInteger ns = Big(c.GetProperty("unix_ns"));
                foreach (int prec in new[] { 12, 14, 18 })
                {
                    BigInteger want = Big(c.GetProperty("parsed" + prec));
                    Check(EmtCore.Parse(S("stamp" + prec)) == want, $"roundtrip {ns} stamp{prec}");
                    Check(EmtCore.Parse(S("mjd" + prec)) == want, $"roundtrip {ns} mjd{prec}");
                    Eq(EmtCore.FormatStamp(ns, prec), S("stamp" + prec), $"roundtrip {ns} format stamp{prec}");
                    Eq(EmtCore.FormatMjd(ns, prec), S("mjd" + prec), $"roundtrip {ns} format mjd{prec}");
                    // format(parse(s), prec) == s
                    Eq(EmtCore.FormatStamp(want, prec), S("stamp" + prec), $"roundtrip {ns} format(parse(stamp{prec}))");
                    Eq(EmtCore.FormatMjd(want, prec), S("mjd" + prec), $"roundtrip {ns} format(parse(mjd{prec}))");
                    Check(want <= ns, $"roundtrip {ns} parsed{prec} <= t");
                }
                Check(Big(c.GetProperty("parsed14")) == ns && Big(c.GetProperty("parsed18")) == ns, $"roundtrip {ns}: 14+ digits are exact");
                BigInteger nsOfDay = ((ns % EmtCore.NsPerDay) + EmtCore.NsPerDay) % EmtCore.NsPerDay;
                Check(EmtCore.ParseTime(S("time18")) == (long)nsOfDay, $"roundtrip {ns} time18");
                Eq(EmtCore.FormatTime(ns, 18), S("time18"), $"roundtrip {ns} format time18");
            }
            counts.Add($"roundtrip {n}");

            n = 0;
            foreach (JsonElement c in v.GetProperty("duration_ok").EnumerateArray())
            {
                n++;
                string s = c.GetProperty("input").GetString()!;
                Check(EmtCore.ParseDuration(s) == Big(c.GetProperty("ns")), "duration_ok " + s);
            }
            counts.Add($"duration_ok {n}");

            n = 0;
            foreach (JsonElement c in v.GetProperty("duration_bad").EnumerateArray())
            {
                n++;
                string s = c.GetString()!;
                Check(Throws<FormatException>(() => EmtCore.ParseDuration(s)), "duration_bad accepted: '" + s + "'");
            }
            counts.Add($"duration_bad {n}");

            n = 0;
            foreach (JsonElement c in v.GetProperty("duration_roundtrip").EnumerateArray())
            {
                n++;
                string S(string k) => c.GetProperty(k).GetString()!;
                BigInteger ns = Big(c.GetProperty("ns"));
                foreach (var (key, unit, prec) in new[] { ("d18", "d", 18), ("d14", "d", 14), ("md15", "md", 15), ("ud12", "ud", 12), ("d6", "d", 6) })
                {
                    BigInteger want = Big(c.GetProperty("parsed_" + key));
                    Eq(EmtCore.FormatDuration(ns, unit, prec), S(key), $"duration_roundtrip {ns} format {key}");
                    Check(EmtCore.ParseDuration(S(key)) == want, $"duration_roundtrip {ns} parse {key}");
                    Eq(EmtCore.FormatDuration(want, unit, prec), S(key), $"duration_roundtrip {ns} format(parse({key}))");
                    if (key != "d6") Check(want == ns, $"duration_roundtrip {ns} {key} is exact");
                }
            }
            counts.Add($"duration_roundtrip {n}");

            n = 0;
            foreach (JsonElement c in v.GetProperty("spoken").EnumerateArray())
            {
                n++;
                int md = c.GetProperty("millidays").GetInt32();
                Eq(EmtCore.Spoken(md), c.GetProperty("text").GetString(), $"spoken {md}");
            }
            Check(Throws<ArgumentOutOfRangeException>(() => EmtCore.Spoken(1000)) && Throws<ArgumentOutOfRangeException>(() => EmtCore.Spoken(-1)), "spoken range");
            Eq(EmtCore.SpokenAt(BigInteger.Parse("1796906937600000000")), "five thirty-four E M T", "spoken at an instant");
            counts.Add($"spoken {n}");

            // ---- draft 6: labels, dates in words, recurrences ----
            n = 0;
            foreach (JsonElement r in v.GetProperty("instants").EnumerateArray())
            {
                EmtFields f = EmtCore.FromUnixNs(Big(r.GetProperty("unix_ns")));
                bool leap = r.GetProperty("leap_week").GetBoolean();
                int day = r.GetProperty("day").GetInt32();
                Check(f.IsoWeek == r.GetProperty("week").GetInt32() + 1 && f.IsoWeekday == r.GetProperty("weekday").GetInt32() + 1 &&
                      f.QuarterNumber == (leap ? (int?)null : r.GetProperty("quarter").GetInt32() + 1) &&
                      f.WeekOfQuarter == (leap ? (int?)null : day % 91 / 7 + 1), "labels " + r.GetProperty("unix_ns").GetString());
                n++;
            }
            counts.Add($"instants (1-based labels) {n}");
            n = 0;
            string[] styles = { "day", "quarter", "season", "year", "week", "display" };
            foreach (JsonElement c in v.GetProperty("words").EnumerateArray())
            {
                n++;
                BigInteger y = Big(c.GetProperty("week_year"));
                string dayText = c.GetProperty("day").GetString()!;
                int day = int.Parse(dayText.Substring(dayText.LastIndexOf(' ') + 1), CultureInfo.InvariantCulture);
                EmtFields f = EmtCore.FromUnixNs(EmtCore.ToUnixNs(y, day, 0));
                int? Opt(string k) => c.GetProperty(k).ValueKind == JsonValueKind.Null ? (int?)null : c.GetProperty(k).GetInt32();
                Check(f.IsoWeek == c.GetProperty("iso_week").GetInt32() && f.IsoWeekday == c.GetProperty("iso_weekday").GetInt32() &&
                      f.QuarterNumber == Opt("quarter_number") && f.WeekOfQuarter == Opt("week_of_quarter") &&
                      f.WeekdayName == c.GetProperty("weekday_name").GetString() && f.LeapWeek == c.GetProperty("leap_week").GetBoolean(),
                      "words labels " + dayText);
                foreach (string st in styles)
                {
                    string want = c.GetProperty(st).GetString()!;
                    Eq(EmtCore.Words(y, day, st), want, $"words {dayText} {st}");
                    Eq(EmtCore.FormatWords(EmtCore.ToUnixNs(y, day, EmtCore.NsPerDay - 1), st), want, $"format words {dayText} {st}");
                    if (st == "display")
                    {
                        Check(Throws<FormatException>(() => EmtCore.ParseWords(want)), "the display line is not read");
                        continue;
                    }
                    var back = EmtCore.ParseWords(want);
                    Check(back.WeekYear == y && back.Day == day, $"parse words {want}");
                    if (st == "season" && want.Contains(" of Fall "))
                        Check(EmtCore.ParseWords(want.Replace(" of Fall ", " of Autumn ")).Day == day, $"parse words Autumn {want}");
                }
            }
            counts.Add($"words {n}");
            n = 0;
            foreach (JsonElement c in v.GetProperty("words_bad").EnumerateArray())
            {
                n++;
                string s = c.GetString()!;
                Check(Throws<FormatException>(() => EmtCore.ParseWords(s)), "words_bad accepted: '" + s + "'");
            }
            counts.Add($"words_bad {n}");
            n = 0;
            foreach (JsonElement c in v.GetProperty("recur_quarter").EnumerateArray())
            {
                n++;
                Check(EmtCore.NthWeekdayOfQuarter(c.GetProperty("quarter_number").GetInt32(), c.GetProperty("n").GetInt32(), c.GetProperty("iso_weekday").GetInt32())
                      == c.GetProperty("day").GetInt32(), "recur_quarter " + c);
            }
            counts.Add($"recur_quarter {n}");
            n = 0;
            foreach (JsonElement c in v.GetProperty("recur_year").EnumerateArray())
            {
                n++;
                Check(EmtCore.NthWeekdayOfYear(Big(c.GetProperty("week_year")), c.GetProperty("n").GetInt32(), c.GetProperty("iso_weekday").GetInt32())
                      == c.GetProperty("day").GetInt32(), "recur_year " + c);
            }
            counts.Add($"recur_year {n}");
            n = 0;
            foreach (JsonElement c in v.GetProperty("next_quarterly").EnumerateArray())
            {
                n++;
                Check(EmtCore.NextQuarterly(Big(c.GetProperty("after_unix_ns")), c.GetProperty("n").GetInt32(), c.GetProperty("iso_weekday").GetInt32())
                      == Big(c.GetProperty("next_unix_ns")), "next_quarterly " + c);
            }
            counts.Add($"next_quarterly {n}");
            Check(Throws<ArgumentOutOfRangeException>(() => EmtCore.NthWeekdayOfQuarter(1, 14, 1)) &&
                  Throws<ArgumentOutOfRangeException>(() => EmtCore.NthWeekdayOfYear(2025, 53, 1)), "recurrence ranges");
            Eq(EmtCore.Words(2026, 346, "display"), "Thursday \u00b7 week 50 \u00b7 Q4", "display line");

            // ---- draft 7: units, dd/cd, durations in words, moons ----
            n = 0;
            foreach (JsonElement c in v.GetProperty("units").EnumerateArray())
            {
                n++;
                string name = c.GetProperty("name").GetString()!, sym = c.GetProperty("symbol").GetString()!;
                var u = Array.Find(EmtCore.Units, x => x.Name == name);
                Check(u.Symbol == sym && u.Nanoseconds == Big(c.GetProperty("ns")), "unit " + name);
                Check(EmtCore.ParseDuration("1" + sym) == Big(c.GetProperty("ns")), "1" + sym);
            }
            Check(EmtCore.Centiday == 864_000_000_000L && EmtCore.Deciday == 8_640_000_000_000L, "unit constants");
            counts.Add($"units {n}");
            n = 0;
            foreach (JsonElement c in v.GetProperty("duration_units").EnumerateArray())
            {
                n++;
                BigInteger ns = Big(c.GetProperty("ns"));
                foreach (var (unit, prec) in new[] { ("dd", 0), ("dd", 3), ("dd", 13), ("cd", 0), ("cd", 2), ("cd", 12) })
                {
                    string key = unit + prec, text = c.GetProperty(key).GetString()!;
                    Eq(EmtCore.FormatDuration(ns, unit, prec), text, $"duration_units {ns} {key}");
                    Check(EmtCore.ParseDuration(text) == Big(c.GetProperty("parsed_" + key)), $"duration_units parse {text}");
                }
            }
            counts.Add($"duration_units {n}");
            n = 0;
            foreach (JsonElement c in v.GetProperty("duration_words").EnumerateArray())
            {
                n++;
                BigInteger ns = Big(c.GetProperty("ns"));
                foreach (var (unit, prec, key) in new[] { ("auto", 0, "auto"), ("cd", 0, "cd0"), ("cd", 2, "cd2"), ("dd", 1, "dd1"), ("d", 3, "d3"), ("md", 0, "md0"), ("ud", 0, "ud0") })
                    foreach (string st in new[] { "short", "formal" })
                    {
                        string k = unit == "auto" ? "auto_" + st : st + "_" + key, want = c.GetProperty(k).GetString()!;
                        Eq(EmtCore.DurationWords(ns, unit, st, prec), want, $"duration_words {ns} {k}");
                        string num = want.Substring(0, want.IndexOf(' '));
                        string sym = unit != "auto" ? unit : want.Contains("deci") ? "dd" : want.Contains("centi") ? "cd" : want.Contains("milli") ? "md" : want.Contains("micro") ? "ud" : "d";
                        Check(EmtCore.ParseDurationWords(want) == EmtCore.ParseDuration(num + sym), "duration words read back " + want);
                    }
            }
            counts.Add($"duration_words {n}");
            n = 0;
            foreach (JsonElement c in v.GetProperty("duration_words_ok").EnumerateArray())
            {
                n++;
                string s = c.GetProperty("input").GetString()!;
                Check(EmtCore.ParseDurationWords(s) == Big(c.GetProperty("ns")), "duration_words_ok " + s);
            }
            counts.Add($"duration_words_ok {n}");
            n = 0;
            foreach (JsonElement c in v.GetProperty("duration_words_bad").EnumerateArray())
            {
                n++;
                string s = c.GetString()!;
                Check(Throws<FormatException>(() => EmtCore.ParseDurationWords(s)), "duration_words_bad accepted: '" + s + "'");
            }
            counts.Add($"duration_words_bad {n}");
            n = 0;
            foreach (JsonElement c in v.GetProperty("moons").EnumerateArray())
            {
                n++;
                BigInteger y = Big(c.GetProperty("week_year"));
                int day = c.GetProperty("day").GetInt32();
                string want = c.GetProperty("words").GetString()!;
                EmtFields f = EmtCore.FromUnixNs(EmtCore.ToUnixNs(y, day, 0));
                int? Opt(string k) => c.GetProperty(k).ValueKind == JsonValueKind.Null ? (int?)null : c.GetProperty(k).GetInt32();
                Check(f.Moon == Opt("moon") && f.DayOfMoon == Opt("day_of_moon"), $"moon labels {y} {day}");
                Eq(EmtCore.Words(y, day, "moon"), want, $"moon words {y} {day}");
                var back = EmtCore.ParseWords(want);
                Check(back.WeekYear == y && back.Day == day, "parse moon words " + want);
            }
            counts.Add($"moons {n}");
            n = 0;
            foreach (JsonElement c in v.GetProperty("moons_bad").EnumerateArray())
            {
                n++;
                string s = c.GetString()!;
                Check(Throws<FormatException>(() => EmtCore.ParseWords(s)), "moons_bad accepted: '" + s + "'");
            }
            counts.Add($"moons_bad {n}");
            Eq(EmtCore.DurationWords(new BigInteger(1_800_000_000_000L)), "2 centi", "30 minutes is 2 centi");

            // ---- the clock-setting plan (the dry-run text), pure logic only ----
            int before = checks;
            var now = new DateTimeOffset(2026, 12, 10, 23, 59, 0, TimeSpan.Zero);
            ClockPlan p = ClockPlan.Resolve("2026@346.534", now);
            Eq(p.Describe(),
               "system clock <- 2026@346.53400 = 2026-12-10T12:48:57.600Z (SetSystemTime wYear=2026 wMonth=12 wDayOfWeek=4 wDay=10 wHour=12 wMinute=48 wSecond=57 wMilliseconds=600)",
               "plan stamp");
            Eq(ClockPlan.Resolve("250emt", now).Utc.ToString("o", CultureInfo.InvariantCulture), "2026-12-10T06:00:00.0000000+00:00", "plan time alone");
            // a time alone uses the UTC day, wherever the caller's local offset puts the date
            Eq(ClockPlan.Resolve("250emt", new DateTimeOffset(2026, 12, 11, 5, 0, 0, TimeSpan.FromHours(9))).Stamp, "2026@346.25000", "plan time alone, other zone");
            Eq(ClockPlan.Resolve("2026@368", now).Describe().Substring(0, 60), "system clock <- 2026@368.00000 = 2027-01-01T00:00:00.000Z (S", "plan: week-year 2026, Gregorian 2027");
            Check(ClockPlan.Resolve("2026@368", now).GregorianYear == 2027, "plan wYear is Gregorian");
            Eq(ClockPlan.Resolve("mjd61384.5", now).Utc.ToString("o", CultureInfo.InvariantCulture), "2026-12-10T12:00:00.0000000+00:00", "plan mjd");
            Check(ClockPlan.Resolve("2026@346.99999999", now).Milliseconds == 999, "plan floors to the millisecond");
            Check(Throws<FormatException>(() => ClockPlan.Resolve("2025@364", now)), "plan rejects a day that does not exist");
            Check(Throws<FormatException>(() => ClockPlan.Resolve("534", now)), "plan rejects a bare number");
            Check(Throws<FormatException>(() => ClockPlan.Resolve("@346.534", now)), "plan rejects the short form");
            Check(Throws<ArgumentOutOfRangeException>(() => ClockPlan.Resolve("10000@000", now)), "plan rejects years Windows cannot hold");
            Check(Throws<ArgumentOutOfRangeException>(() => ClockPlan.Resolve("1500@000", now)), "plan rejects before 1601");
            counts.Add($"clock plan checks {checks - before}");

            foreach (string c in counts) Console.WriteLine("  " + c);
            Console.WriteLine($"{checks} checks, {failures} failures");
            return failures == 0 ? 0 : 1;
        }
    }
}
