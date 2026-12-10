// Batch-protocol driver (see ../PROTOCOL.md) for libs/dotnet. Calls the public API only.
using System;
using System.Globalization;
using System.IO;
using System.Numerics;
using System.Text;
using EarthMetricTime;

var input = new StreamReader(Console.OpenStandardInput(), new UTF8Encoding(false));
var output = new StreamWriter(Console.OpenStandardOutput(), new UTF8Encoding(false)) { NewLine = "\n", AutoFlush = false };
string? line;
while ((line = input.ReadLine()) != null)
{
    string answer;
    try { answer = Answer(line.Split('\t')); }
    catch (Unsupported) { answer = "UNSUPPORTED"; }
    catch (Exception) { answer = "ERR"; }
    output.WriteLine(answer);
}
output.Flush();

static BigInteger Big(string s) => BigInteger.Parse(s, NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture);
static int Int(string s)
{
    var b = Big(s);
    if (b < int.MinValue || b > int.MaxValue) throw new Unsupported();
    return (int)b;
}
static long Long(string s)
{
    var b = Big(s);
    if (b < long.MinValue || b > long.MaxValue) throw new Unsupported();
    return (long)b;
}
static string B(bool b) => b ? "1" : "0";

static string Answer(string[] f)
{
    switch (f[0])
    {
        case "format":
        {
            var t = EmtInstant.FromUnixNanoseconds(Big(f[3]));
            int p = Int(f[2]);
            return f[1] switch
            {
                "stamp" => t.ToStamp(p),
                "date" => t.ToDate(),
                "restricted" => t.ToRestricted(p),
                "url" => t.ToUrl(p),
                "short" => t.ToShort(p),
                "time" => t.ToTime(p),
                "clock" => t.ToClock(p),
                "mjd" => t.ToMjd(p),
                _ => throw new FormatException(),
            };
        }
        case "native": // EMT -> DateTimeOffset -> EMT, through the public adapter
            return EmtInstant.FromDateTimeOffset(EmtInstant.FromUnixNanoseconds(Big(f[1])).ToDateTimeOffset()).ToStamp(18);
        case "parse": return EmtInstant.Parse(f[1]).UnixNanoseconds.ToString(CultureInfo.InvariantCulture);
        case "parseurl": return EmtInstant.ParseUrl(f[1]).UnixNanoseconds.ToString(CultureInfo.InvariantCulture);
        case "time": return EmtInstant.ParseTimeOfDay(f[1]).ToString(CultureInfo.InvariantCulture);
        case "fields":
        {
            var t = EmtInstant.FromUnixNanoseconds(Big(f[1]));
            return string.Join(" ", t.WeekYear, t.Day, t.NanosecondOfDay, t.Weekday, t.Week, t.Quarter,
                B(t.IsLeapWeek), B(t.IsLongYear), t.MjdDay);
        }
        case "duration":
        {
            var unit = f[1] switch
            {
                "d" => EmtDurationUnit.Days, "md" => EmtDurationUnit.Millidays, "ud" => EmtDurationUnit.Microdays,
                _ => throw new FormatException(),
            };
            return EmtDuration.FromNanoseconds(Big(f[3])).ToString(unit, Int(f[2]));
        }
        case "parseduration":
        {
            var ns = EmtDuration.ParseNanoseconds(f[1]);
            if (ns < long.MinValue || ns > long.MaxValue) return "ERR";
            return ns.ToString(CultureInfo.InvariantCulture);
        }
        case "spoken": return EmtInstant.SpokenTime(Int(f[1]));
        case "plusyears":
        {
            var t = EmtInstant.FromUnixNanoseconds(Big(f[1]));
            var mode = f[3] switch { "clamp" => YearOverflow.Clamp, "error" => YearOverflow.Throw, _ => throw new FormatException() };
            return t.PlusYears(Int(f[2]), mode).UnixNanoseconds.ToString(CultureInfo.InvariantCulture);
        }
        case "yearinfo":
        {
            int y = Int(f[1]);
            return EmtCalendar.YearStartUnixDay(y).ToString(CultureInfo.InvariantCulture) + " " + EmtCalendar.YearLength(y);
        }
        case "fromfields":
            return EmtInstant.FromFields(Int(f[1]), Int(f[2]), Long(f[3])).UnixNanoseconds.ToString(CultureInfo.InvariantCulture);
        default: throw new FormatException();
    }
}

sealed class Unsupported : Exception { }
