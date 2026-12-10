// The shared vectors through the netstandard2.0 build of EarthMetricTime, on .NET Framework 4.8.
using System;
using System.IO;
using System.Linq;
using System.Numerics;
using System.Runtime.Versioning;
using System.Text.Json;
using EarthMetricTime;
using Xunit;

public class VectorsOnNetFramework
{
    private static readonly JsonElement V = Load();

    private static JsonElement Load()
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        while (dir != null && !File.Exists(Path.Combine(dir.FullName, "vectors", "vectors.json"))) dir = dir.Parent;
        if (dir == null) throw new FileNotFoundException("vectors/vectors.json not found above " + AppContext.BaseDirectory);
        return JsonDocument.Parse(File.ReadAllText(Path.Combine(dir.FullName, "vectors", "vectors.json"))).RootElement;
    }

    [Fact]
    public void RunsOnNetFrameworkAgainstTheNetStandardBuild()
    {
        Assert.StartsWith(".NET Framework 4", System.Runtime.InteropServices.RuntimeInformation.FrameworkDescription);
        var target = typeof(EmtInstant).Assembly.GetCustomAttributes(typeof(TargetFrameworkAttribute), false)
            .Cast<TargetFrameworkAttribute>().Single().FrameworkName;
        Assert.Equal(".NETStandard,Version=v2.0", target);
    }

    [Fact]
    public void Instants()
    {
        int n = 0;
        foreach (var r in V.GetProperty("instants").EnumerateArray())
        {
            var t = EmtInstant.FromUnixNanoseconds(BigInteger.Parse(r.GetProperty("unix_ns").GetString()));
            Assert.Equal(r.GetProperty("week_year").GetInt32(), t.WeekYear);
            Assert.Equal(r.GetProperty("day").GetInt32(), t.Day);
            Assert.Equal(long.Parse(r.GetProperty("ns_of_day").GetString()), t.NanosecondOfDay);
            Assert.Equal(r.GetProperty("weekday").GetInt32(), (int)t.Weekday);
            Assert.Equal(r.GetProperty("week").GetInt32(), t.Week);
            Assert.Equal(r.GetProperty("quarter").GetInt32(), t.Quarter);
            Assert.Equal(r.GetProperty("leap_week").GetBoolean(), t.IsLeapWeek);
            Assert.Equal(r.GetProperty("long_year").GetBoolean(), t.IsLongYear);
            Assert.Equal(r.GetProperty("mjd_day").GetInt64(), t.MjdDay);
            Assert.Equal(r.GetProperty("date").GetString(), t.ToDate());
            Assert.Equal(r.GetProperty("stamp3").GetString(), t.ToStamp(3));
            Assert.Equal(r.GetProperty("stamp5").GetString(), t.ToString());
            Assert.Equal(r.GetProperty("stamp9").GetString(), t.ToStamp(9));
            Assert.Equal(r.GetProperty("restricted3").GetString(), t.ToRestricted(3));
            Assert.Equal(r.GetProperty("url3").GetString(), t.ToUrl(3));
            Assert.Equal(r.GetProperty("time5").GetString(), t.ToTime(5));
            Assert.Equal(r.GetProperty("clock3").GetString(), t.ToClock(3));
            Assert.Equal(r.GetProperty("short3").GetString(), t.ToShort(3));
            Assert.Equal(r.GetProperty("mjd5").GetString(), t.ToMjd(5));
            Assert.Equal(t, EmtInstant.Parse(t.ToStamp(14)));
            n++;
        }
        Assert.Equal(6576, n);
    }

    [Fact]
    public void ParseOkBadAndRoundtrip()
    {
        foreach (var c in V.GetProperty("parse_ok").EnumerateArray())
            Assert.Equal(BigInteger.Parse(c.GetProperty("unix_ns").GetString()), EmtInstant.Parse(c.GetProperty("input").GetString()).UnixNanoseconds);
        foreach (var s in V.GetProperty("parse_bad").EnumerateArray())
            Assert.False(EmtInstant.TryParse(s.GetString(), out _), s.GetString());
        foreach (var r in V.GetProperty("roundtrip").EnumerateArray())
            foreach (var p in new[] { "12", "14", "18" })
                Assert.Equal(BigInteger.Parse(r.GetProperty("parsed" + p).GetString()), EmtInstant.Parse(r.GetProperty("stamp" + p).GetString()).UnixNanoseconds);
        foreach (var c in V.GetProperty("duration_ok").EnumerateArray())
            Assert.Equal(BigInteger.Parse(c.GetProperty("ns").GetString()), EmtDuration.ParseNanoseconds(c.GetProperty("input").GetString()));
        foreach (var s in V.GetProperty("duration_bad").EnumerateArray())
            Assert.False(EmtDuration.TryParse(s.GetString(), out _), s.GetString());
        var now = DateTimeOffset.UtcNow;
        Assert.Equal(now.UtcTicks, now.ToEmt().ToDateTimeOffset().UtcTicks);
    }
}
