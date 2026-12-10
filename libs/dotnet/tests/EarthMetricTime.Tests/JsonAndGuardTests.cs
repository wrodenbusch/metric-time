using System;
using System.ComponentModel.DataAnnotations;
using System.Linq;
using System.Net.Mail;
using System.Reflection;
using System.Runtime.Versioning;
using System.Text.Json;
using Xunit;
using Xunit.Abstractions;

namespace EarthMetricTime.Tests
{
    public class JsonTests
    {
        private sealed class Event
        {
            public string? Name { get; set; }
            public EmtInstant At { get; set; }
            public EmtInstant? Maybe { get; set; }
        }

        [Fact]
        public void Default_converter_writes_a_stamp_string()
        {
            var e = new Event { Name = "x", At = EmtInstant.Parse("2026@346.53412") };
            string json = JsonSerializer.Serialize(e);
            Assert.Equal("{\"Name\":\"x\",\"At\":\"2026@346.534120000000000000\",\"Maybe\":null}", json.Replace("\\u0040", "@"));
            Event back = JsonSerializer.Deserialize<Event>(json)!;
            Assert.Equal(e.At, back.At);
            Assert.Null(back.Maybe);
            Assert.Equal(e.At, JsonSerializer.Deserialize<EmtInstant>("\"2026emt346.53412\""));
            Assert.Equal(e.At, JsonSerializer.Deserialize<EmtInstant>("\"mjd61384.53412\""));
        }

        [Fact]
        public void Default_converter_is_strict_and_never_accepts_numbers()
        {
            foreach (string s in Vectors.Strings("parse_bad"))
                Assert.Throws<JsonException>(() => JsonSerializer.Deserialize<EmtInstant>(JsonSerializer.Serialize(s)));
            Assert.Throws<JsonException>(() => JsonSerializer.Deserialize<EmtInstant>("61384.534"));
            Assert.Throws<JsonException>(() => JsonSerializer.Deserialize<EmtInstant>("null"));
        }

        [Fact]
        public void Default_and_ns_converters_are_lossless_on_every_row_and_short_stamps_are_readings()
        {
            var stamp18 = new JsonSerializerOptions();
            stamp18.Converters.Add(new EmtInstantJsonConverter(18));
            var stamp9 = new JsonSerializerOptions();
            stamp9.Converters.Add(new EmtInstantJsonConverter(9));
            var stamp14 = new JsonSerializerOptions();
            stamp14.Converters.Add(new EmtInstantJsonConverter(EmtInstantJsonConverter.LosslessPrecision));
            var exact = new JsonSerializerOptions();
            exact.Converters.Add(new EmtInstantUnixNanosecondsJsonConverter());
            int n = 0, early9 = 0;
            foreach (JsonElement r in Vectors.Section("instants"))
            {
                EmtInstant t = EmtInstant.FromUnixNanoseconds(r.Big("unix_ns"));
                Assert.Equal("\"" + r.Str("unix_ns") + "\"", JsonSerializer.Serialize(t, exact));
                Assert.Equal(t, JsonSerializer.Deserialize<EmtInstant>(JsonSerializer.Serialize(t, exact), exact));

                // default converter: 18 digits, exact
                Assert.Equal(t.ToStamp(18), JsonSerializer.Deserialize<string>(JsonSerializer.Serialize(t)));
                Assert.Equal(t, JsonSerializer.Deserialize<EmtInstant>(JsonSerializer.Serialize(t, stamp14)));
                Assert.Equal(t, JsonSerializer.Deserialize<EmtInstant>(JsonSerializer.Serialize(t)));
                Assert.Equal(t, JsonSerializer.Deserialize<EmtInstant>(JsonSerializer.Serialize(t, stamp18), stamp18));

                // an explicit 9-digit converter writes a reading: never later, less than 86 400 ns early,
                // and still readable by the default converter
                string j9 = JsonSerializer.Serialize(t, stamp9);
                Assert.Equal(r.Str("stamp9"), JsonSerializer.Deserialize<string>(j9));
                EmtInstant back = JsonSerializer.Deserialize<EmtInstant>(j9);
                Assert.True(back <= t && (t - back).Nanoseconds < 86_400);
                if (back != t) early9++;
                n++;
            }
            Assert.Equal(6576, n);
            Assert.True(early9 > 0);
            Output.WriteLine($"JSON: {n} rows exact through the default 18-digit stamp, a 14-digit stamp and the unix-ns converter; {early9} rows come back early through a 9-digit stamp");
            Assert.Throws<JsonException>(() => JsonSerializer.Deserialize<EmtInstant>("12", exact));
            Assert.Throws<JsonException>(() => JsonSerializer.Deserialize<EmtInstant>("\"1e9\"", exact));
        }

        private ITestOutputHelper Output { get; }
        public JsonTests(ITestOutputHelper output) => Output = output;
    }

    /// <summary>SPEC §4: a stamp has the shape of an e-mail address. These tests pin what the BCL validators really do.</summary>
    public class InteropGuardTests
    {
        private static readonly string[] Stamps = { "2026@346.534", "2026@046.534", "2026@100.5" };
        private readonly ITestOutputHelper _out;
        public InteropGuardTests(ITestOutputHelper output) => _out = output;

        [Fact]
        public void Library_recognises_stamps_so_callers_can_screen_them_out()
        {
            foreach (string s in Stamps)
            {
                Assert.True(EmtInstant.LooksLikeStamp(s));
                Assert.True(EmtInstant.TryParse(s, out _));
            }
            foreach (string s in new[] { "user@example.com", "2026@example.com", "a2026@346.534", "2026@346.534.com", "2026emt346.534", "", "2026@346.534\n" })
                Assert.False(EmtInstant.LooksLikeStamp(s), s);
            Assert.False(EmtInstant.LooksLikeStamp(null));
        }

        [Fact]
        public void Bcl_validators_observed_behaviour()
        {
            foreach (string s in Stamps)
            {
                bool emailAttr = new EmailAddressAttribute().IsValid(s);
                bool mailAddress = MailAddress.TryCreate(s, out _);
                bool absoluteUri = Uri.TryCreate(s, UriKind.Absolute, out _);
                bool wellFormed = Uri.IsWellFormedUriString(s, UriKind.Absolute);
                UriHostNameType host = Uri.CheckHostName(s);
                _out.WriteLine($"{s}: EmailAddressAttribute={emailAttr} MailAddress.TryCreate={mailAddress} Uri.TryCreate(Absolute)={absoluteUri} IsWellFormedUriString={wellFormed} CheckHostName={host}");

                // HAZARD (documented in README): both BCL e-mail checks ACCEPT a stamp. They only look for one '@'
                // with something on each side. Screen with EmtInstant.LooksLikeStamp before validating an e-mail.
                Assert.True(emailAttr);
                Assert.True(mailAddress);
                // Safe: a stamp is not a URL and not a host name.
                Assert.False(absoluteUri);
                Assert.False(wellFormed);
                Assert.Equal(UriHostNameType.Unknown, host);
            }
        }

        [Fact]
        public void Stamp_after_double_slash_becomes_userinfo_and_ip_address()
        {
            var uri = new Uri("http://2026@046.534/");
            _out.WriteLine($"http://2026@046.534/ -> UserInfo={uri.UserInfo} Host={uri.Host} HostNameType={uri.HostNameType}");
            Assert.Equal("2026", uri.UserInfo);                 // the year became a user name
            Assert.NotEqual("2026@046.534", uri.Host);
        }

        [Fact]
        public void Url_form_survives_a_uri()
        {
            EmtInstant t = EmtInstant.Parse("2026@046.534");
            var uri = new Uri("https://example.com/at/" + t.ToUrl(3) + "?t=" + t.ToUrl(3));
            Assert.Equal("example.com", uri.Host);
            Assert.Equal("", uri.UserInfo);
            Assert.Equal("/at/2026%40046.534", uri.AbsolutePath);
            Assert.Equal(t, EmtInstant.ParseUrl(uri.Segments.Last()));
            Assert.Equal(t, EmtInstant.Parse(Uri.UnescapeDataString(uri.Segments.Last())));
            Assert.Equal(t.ToUrl(3), Uri.EscapeDataString(t.ToStamp(3)));
        }
    }

    /// <summary>SPEC §2 naming rule and §4.5 no-float rule, enforced by reflection over the public API.</summary>
    public class ApiShapeTests
    {
        private static readonly Assembly[] Assemblies = { typeof(EmtInstant).Assembly, typeof(EarthMetricTime.NodaTime.EmtNodaTimeExtensions).Assembly };

        [Fact]
        public void No_public_member_is_called_plain_year()
        {
            var names = Assemblies.SelectMany(a => a.GetExportedTypes())
                .SelectMany(t => t.GetMembers(BindingFlags.Public | BindingFlags.Instance | BindingFlags.Static | BindingFlags.DeclaredOnly))
                .Select(m => m.Name).ToList();
            Assert.Contains("WeekYear", names);
            Assert.DoesNotContain(names, n => n.Equals("Year", StringComparison.OrdinalIgnoreCase)
                || n.Equals("get_Year", StringComparison.OrdinalIgnoreCase) || n.Equals("GetYear", StringComparison.OrdinalIgnoreCase));
        }

        [Fact]
        public void No_public_api_takes_or_returns_binary_floating_point()
        {
            Type[] floats = { typeof(double), typeof(float), typeof(decimal), typeof(Half) };
            foreach (MethodBase m in Assemblies.SelectMany(a => a.GetExportedTypes())
                .SelectMany(t => t.GetMembers(BindingFlags.Public | BindingFlags.Instance | BindingFlags.Static | BindingFlags.DeclaredOnly)).OfType<MethodBase>())
            {
                Assert.DoesNotContain(m.GetParameters(), p => floats.Contains(p.ParameterType));
                if (m is MethodInfo mi) Assert.DoesNotContain(mi.ReturnType, floats);
            }
        }

        [Fact]
        public void Tests_run_against_the_intended_build_of_the_library()
        {
            string? core = typeof(EmtInstant).Assembly.GetCustomAttribute<TargetFrameworkAttribute>()?.FrameworkName;
            string? noda = typeof(EarthMetricTime.NodaTime.EmtNodaTimeExtensions).Assembly.GetCustomAttribute<TargetFrameworkAttribute>()?.FrameworkName;
#if EMT_NETSTANDARD_ASSET
            Assert.Equal(".NETStandard,Version=v2.0", core);
            Assert.Equal(".NETStandard,Version=v2.0", noda);
            Assert.Null(typeof(EmtInstant).GetMethod("ToDateOnly"));
#else
            Assert.Equal(".NETCoreApp,Version=v8.0", core);
            Assert.Equal(".NETCoreApp,Version=v8.0", noda);
            Assert.NotNull(typeof(EmtInstant).GetMethod("ToDateOnly"));
#endif
        }
    }
}
