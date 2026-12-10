package com.earthmetrictime.jackson;

import com.earthmetrictime.EmtInstant;
import com.earthmetrictime.EmtTime;
import com.fasterxml.jackson.core.JsonGenerator;
import com.fasterxml.jackson.core.JsonParser;
import com.fasterxml.jackson.core.JsonToken;
import com.fasterxml.jackson.databind.DeserializationContext;
import com.fasterxml.jackson.databind.KeyDeserializer;
import com.fasterxml.jackson.databind.SerializerProvider;
import com.fasterxml.jackson.databind.deser.std.StdScalarDeserializer;
import com.fasterxml.jackson.databind.module.SimpleModule;
import com.fasterxml.jackson.databind.ser.std.StdScalarSerializer;
import java.io.IOException;
import java.math.BigInteger;
import java.time.DateTimeException;

/**
 * Jackson 2.x module for {@link EmtInstant} and {@link EmtTime}.
 *
 * <p>Values are always JSON <em>strings</em>, never numbers (SPEC 4.5: no binary floating-point
 * day counts). {@code new EmtModule()} is <strong>lossless</strong>: it writes an
 * {@code EmtInstant} as a stamp with 18 fraction digits (the maximum) and an {@code EmtTime} with 18
 * digits; 14 or more carry a nanosecond exactly (SPEC 3). {@code new EmtModule(precision)} writes shorter
 * (or longer) stamps; below 14 digits that is a reading, not a lossless encoding.
 * {@link #lossless()} writes the exact instant as a decimal string of Unix nanoseconds instead.
 * The deserializer accepts stamps of any precision, the restricted and day-count forms and
 * Unix-nanosecond strings, whichever way the module was configured.
 *
 * <p>Registered for {@code ObjectMapper.findAndRegisterModules()} with the default settings.
 */
public final class EmtModule extends SimpleModule {

    private static final long serialVersionUID = 1L;

    /** The fewest fraction digits that carry a nanosecond instant exactly. */
    public static final int LOSSLESS_PRECISION = 14;

    /** Fraction digits written by {@code new EmtModule()}: the maximum the specification allows. */
    public static final int DEFAULT_PRECISION = 18;

    /** Writes stamps with 18 fraction digits, {@code "2026@346.534120000000000000"}. Lossless. */
    public EmtModule() {
        this(DEFAULT_PRECISION, false);
    }

    /**
     * Writes stamps with the given number of fraction digits (0-18). Lossless from 14 digits
     * on; below that the value read back is the earliest nanosecond of the named interval.
     * Times of day are written with the same number of digits (at least three).
     */
    public EmtModule(int stampPrecision) {
        this(stampPrecision, false);
    }

    private EmtModule(int stampPrecision, boolean unixNanos) {
        super("EarthMetricTime");
        if (stampPrecision < 0 || stampPrecision > 18) {
            throw new IllegalArgumentException("precision must be 0..18: " + stampPrecision);
        }
        addSerializer(EmtInstant.class, new InstantSerializer(stampPrecision, unixNanos));
        addDeserializer(EmtInstant.class, new InstantDeserializer());
        addKeyDeserializer(EmtInstant.class, new InstantKeyDeserializer());
        addKeySerializer(EmtInstant.class, new InstantKeySerializer(stampPrecision, unixNanos));
        addSerializer(EmtTime.class, new TimeSerializer(Math.max(3, stampPrecision)));
        addDeserializer(EmtTime.class, new TimeDeserializer());
    }

    /**
     * Writes the exact instant as a decimal string of nanoseconds since the Unix epoch,
     * {@code "1796906937600000000"}. Round-trips every {@code EmtInstant}.
     */
    public static EmtModule lossless() {
        return new EmtModule(DEFAULT_PRECISION, true);
    }

    static EmtInstant read(String text) {
        int n = text.length();
        boolean integer = n > 0;
        for (int i = 0; i < n && integer; i++) {
            char c = text.charAt(i);
            integer = (c >= '0' && c <= '9') || (c == '-' && i == 0 && n > 1);
        }
        // A stamp always contains '@', "emt" or "mjd", so a bare integer can only be Unix nanoseconds.
        return integer ? EmtInstant.ofUnixNanos(new BigInteger(text)) : EmtInstant.parse(text);
    }

    private static final class InstantSerializer extends StdScalarSerializer<EmtInstant> {
        private static final long serialVersionUID = 1L;
        private final int precision;
        private final boolean unixNanos;

        InstantSerializer(int precision, boolean unixNanos) {
            super(EmtInstant.class);
            this.precision = precision;
            this.unixNanos = unixNanos;
        }

        @Override
        public void serialize(EmtInstant value, JsonGenerator gen, SerializerProvider provider) throws IOException {
            gen.writeString(unixNanos ? value.toUnixNanos().toString() : value.formatStamp(precision));
        }
    }

    /** Map keys are written the same way as values, so they are lossless by default too. */
    private static final class InstantKeySerializer extends com.fasterxml.jackson.databind.JsonSerializer<EmtInstant> {
        private final int precision;
        private final boolean unixNanos;

        InstantKeySerializer(int precision, boolean unixNanos) {
            this.precision = precision;
            this.unixNanos = unixNanos;
        }

        @Override
        public void serialize(EmtInstant value, JsonGenerator gen, SerializerProvider provider) throws IOException {
            gen.writeFieldName(unixNanos ? value.toUnixNanos().toString() : value.formatStamp(precision));
        }
    }

    private static final class InstantDeserializer extends StdScalarDeserializer<EmtInstant> {
        private static final long serialVersionUID = 1L;

        InstantDeserializer() {
            super(EmtInstant.class);
        }

        @Override
        public EmtInstant deserialize(JsonParser p, DeserializationContext ctxt) throws IOException {
            if (p.currentToken() != JsonToken.VALUE_STRING) {
                return (EmtInstant) ctxt.handleUnexpectedToken(EmtInstant.class, p);
            }
            String text = p.getText();
            try {
                return read(text);
            } catch (DateTimeException e) {
                return (EmtInstant) ctxt.handleWeirdStringValue(EmtInstant.class, text, e.getMessage());
            }
        }
    }

    private static final class InstantKeyDeserializer extends KeyDeserializer {
        @Override
        public Object deserializeKey(String key, DeserializationContext ctxt) throws IOException {
            try {
                return read(key);
            } catch (DateTimeException e) {
                return ctxt.handleWeirdKey(EmtInstant.class, key, e.getMessage());
            }
        }
    }

    private static final class TimeSerializer extends StdScalarSerializer<EmtTime> {
        private static final long serialVersionUID = 1L;

        private final int precision;

        TimeSerializer(int precision) {
            super(EmtTime.class);
            this.precision = precision;
        }

        @Override
        public void serialize(EmtTime value, JsonGenerator gen, SerializerProvider provider) throws IOException {
            gen.writeString(value.format(precision));
        }
    }

    private static final class TimeDeserializer extends StdScalarDeserializer<EmtTime> {
        private static final long serialVersionUID = 1L;

        TimeDeserializer() {
            super(EmtTime.class);
        }

        @Override
        public EmtTime deserialize(JsonParser p, DeserializationContext ctxt) throws IOException {
            if (p.currentToken() != JsonToken.VALUE_STRING) {
                return (EmtTime) ctxt.handleUnexpectedToken(EmtTime.class, p);
            }
            String text = p.getText();
            try {
                return EmtTime.parse(text);
            } catch (DateTimeException e) {
                return (EmtTime) ctxt.handleWeirdStringValue(EmtTime.class, text, e.getMessage());
            }
        }
    }
}
