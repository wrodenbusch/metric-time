using System;
using System.Globalization;
using System.Numerics;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace EarthMetricTime
{
    /// <summary>
    /// The default <c>System.Text.Json</c> converter for <see cref="EmtInstant"/>: a JSON string holding a stamp with
    /// 18 fraction digits, <c>"2026@346.534120000000000000"</c>. Reads a stamp, the restricted form or a day count, strictly.
    /// </summary>
    /// <remarks>
    /// LOSSLESS by default: 14 or more fraction digits carry a nanosecond instant exactly (SPEC §3) and the default
    /// writes the full 18, so the value read back equals the value written. A converter constructed with fewer than 14 digits writes a <i>reading</i>: the
    /// value read back is the earliest nanosecond of the written interval, never later than the original. Stamps of
    /// any length (0–18 digits) are accepted on read. <see cref="EmtInstantUnixNanosecondsJsonConverter"/> is the
    /// alternative for consumers that want an integer.
    /// </remarks>
    public sealed class EmtInstantJsonConverter : JsonConverter<EmtInstant>
    {
        private readonly int _precision;

        /// <summary>The smallest precision at which a stamp carries a nanosecond instant exactly.</summary>
        public const int LosslessPrecision = 14;

        /// <summary>The precision the parameterless converter writes: the maximum, 18 digits.</summary>
        public const int DefaultPrecision = EmtCalendar.MaxFractionDigits;

        public EmtInstantJsonConverter() : this(DefaultPrecision) { }

        /// <param name="precision">Fraction digits written, 0–18.</param>
        public EmtInstantJsonConverter(int precision)
        {
            if (precision < 0 || precision > EmtCalendar.MaxFractionDigits)
                throw new ArgumentOutOfRangeException(nameof(precision));
            _precision = precision;
        }

        public override EmtInstant Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
        {
            if (reader.TokenType != JsonTokenType.String)
                throw new JsonException("An Earth Metric Time stamp must be a JSON string.");
            string? s = reader.GetString();
            if (!EmtInstant.TryParse(s, out EmtInstant value))
                throw new JsonException("Not an Earth Metric Time string: '" + s + "'.");
            return value;
        }

        public override void Write(Utf8JsonWriter writer, EmtInstant value, JsonSerializerOptions options) =>
            writer.WriteStringValue(value.ToStamp(_precision));
    }

    /// <summary>
    /// Another lossless converter: the instant as a JSON string of integer nanoseconds since the Unix epoch
    /// (a string, because the value overflows both a double and, outside 1678–2262, a 64-bit integer).
    /// </summary>
    public sealed class EmtInstantUnixNanosecondsJsonConverter : JsonConverter<EmtInstant>
    {
        public override EmtInstant Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
        {
            if (reader.TokenType != JsonTokenType.String)
                throw new JsonException("Unix nanoseconds must be a JSON string of decimal digits.");
            string? s = reader.GetString();
            if (s is null || s.Length > 40
                || !BigInteger.TryParse(s, NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out BigInteger ns)
                || !EmtInstant.TryFromUnixNanoseconds(ns, out EmtInstant value))
                throw new JsonException("Not a Unix nanosecond count in range: '" + s + "'.");
            return value;
        }

        public override void Write(Utf8JsonWriter writer, EmtInstant value, JsonSerializerOptions options) =>
            writer.WriteStringValue(value.UnixNanoseconds.ToString(CultureInfo.InvariantCulture));
    }

    /// <summary>
    /// The default <c>System.Text.Json</c> converter for <see cref="EmtDuration"/>: a JSON string of decimal days with 18
    /// fraction digits, <c>"0.062500000000000000d"</c>. LOSSLESS: 14 or more fraction digits of a day carry a nanosecond
    /// duration exactly (SPEC §3). Reads any written duration (<c>d</c>, <c>md</c>, <c>ud</c>, <c>µd</c>) strictly.
    /// </summary>
    /// <remarks>Without this converter System.Text.Json would serialise the <see cref="System.Numerics.BigInteger"/> property
    /// field by field and read it back as zero, silently.</remarks>
    public sealed class EmtDurationJsonConverter : JsonConverter<EmtDuration>
    {
        public override EmtDuration Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
        {
            if (reader.TokenType != JsonTokenType.String)
                throw new JsonException("An Earth Metric Time duration must be a JSON string such as \"0.0625d\".");
            string? s = reader.GetString();
            if (!EmtDuration.TryParse(s, out EmtDuration value))
                throw new JsonException("Not an Earth Metric Time duration: '" + s + "'.");
            return value;
        }

        public override void Write(Utf8JsonWriter writer, EmtDuration value, JsonSerializerOptions options) =>
            writer.WriteStringValue(value.ToString(EmtDurationUnit.Days, EmtCalendar.MaxFractionDigits));
    }
}
