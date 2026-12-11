// Shared by all three smoke projects: uses only the public API of the installed packages
// and returns a report whose every line is asserted by run.sh.
using System;
using System.Linq;
using System.Numerics;
using System.Reflection;
using System.Runtime.Versioning;
using System.Text.Json;
using EarthMetricTime;
using EarthMetricTime.NodaTime;

public static class Smoke
{
    public static string Report()
    {
        EmtInstant t = EmtInstant.Parse("2026@346.534");
        var json = new JsonSerializerOptions();
        json.Converters.Add(new EmtInstantJsonConverter());
        string encoded = JsonSerializer.Serialize(t, json);
        EmtInstant decoded = JsonSerializer.Deserialize<EmtInstant>(encoded, json);
        NodaTime.Instant noda = t.ToInstant();
        return string.Join("\n", new[]
        {
            "stamp=" + t.ToStamp(3),
            "fields=" + t.WeekYear + "," + t.Day + "," + t.Weekday,
            "unix_ns=" + t.UnixNanoseconds,
            "newyear=" + EmtInstant.FromUnixSeconds(1798761600).ToStamp(0),
            "duration_ns=" + EmtDuration.Parse("62.5md").Nanoseconds,
            "json=" + encoded,
            "json_roundtrip=" + (decoded == t),
            "noda_ms=" + noda.ToUnixTimeMilliseconds(),
            "noda_back=" + NodaTime.Instant.FromUnixTimeSeconds(1798761600).ToEmt().ToStamp(0),
            "spoken=" + EmtInstant.SpokenTime(534),
            "words=" + t.ToWords() + " | " + t.ToWords(EmtWordsStyle.Display),
            "parse_words=" + EmtInstant.ParseWords("the 1st Thursday of Spring 2026").ToStamp(0),
            "next_quarterly=" + t.NextQuarterly(3, 1).ToStamp(0),
            "duration_json=" + JsonSerializer.Serialize(EmtDuration.Parse("62.5md")) + " "
                + (JsonSerializer.Deserialize<EmtDuration>(JsonSerializer.Serialize(EmtDuration.Parse("62.5md"))) == EmtDuration.Parse("62.5md")),
            "draft7=" + EmtDuration.Parse("2cd").ToWords() + " | " + EmtDuration.Parse("2cd").ToWords(EmtDurationWordsStyle.Formal)
                + " | " + EmtDuration.ParseWords("1 deci").Nanoseconds + " | " + EmtUnits.Centiday + " | " + t.ToWords(EmtWordsStyle.Moon),
            "core_asset=" + Tfm(typeof(EmtInstant).Assembly),
            "noda_asset=" + Tfm(typeof(EmtNodaTimeExtensions).Assembly),
        });
    }

    // The framework the loaded assembly was BUILT for, i.e. which lib/ folder of the package it came from.
    private static string Tfm(Assembly a) =>
        a.GetCustomAttributes(typeof(TargetFrameworkAttribute), false).Cast<TargetFrameworkAttribute>().First().FrameworkName;
}
