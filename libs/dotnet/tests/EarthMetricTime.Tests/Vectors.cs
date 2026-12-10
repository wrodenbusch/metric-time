using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Numerics;
using System.Text.Json;

namespace EarthMetricTime.Tests
{
    /// <summary>Loads the WHOLE shared vector file, vectors/vectors.json at the repository root.</summary>
    internal static class Vectors
    {
        private static readonly Lazy<JsonElement> LazyRoot = new Lazy<JsonElement>(Load);

        public static JsonElement Root => LazyRoot.Value;

        private static JsonElement Load()
        {
            string? dir = AppContext.BaseDirectory;
            while (dir != null)
            {
                string candidate = Path.Combine(dir, "vectors", "vectors.json");
                if (File.Exists(candidate) && File.Exists(Path.Combine(dir, "SPEC.md")))
                    return JsonDocument.Parse(File.ReadAllBytes(candidate)).RootElement.Clone();
                dir = Path.GetDirectoryName(dir);
            }
            throw new FileNotFoundException("vectors/vectors.json not found above " + AppContext.BaseDirectory);
        }

        public static List<JsonElement> Section(string name) => Root.GetProperty(name).EnumerateArray().ToList();
        public static List<string> Strings(string name) => Section(name).Select(e => e.GetString()!).ToList();
        public static BigInteger Big(this JsonElement e, string name) => BigInteger.Parse(e.GetProperty(name).GetString()!, System.Globalization.CultureInfo.InvariantCulture);
        public static string Str(this JsonElement e, string name) => e.GetProperty(name).GetString()!;
        public static int Int(this JsonElement e, string name) => e.GetProperty(name).GetInt32();
        public static long Long(this JsonElement e, string name) => e.GetProperty(name).GetInt64();
        public static bool Bool(this JsonElement e, string name) => e.GetProperty(name).GetBoolean();
    }
}
