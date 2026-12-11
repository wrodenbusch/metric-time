package org.earthmetrictime.jackson;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import org.earthmetrictime.EmtInstant;
import org.earthmetrictime.EmtTime;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.JsonMappingException;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.math.BigInteger;
import java.util.Collections;
import java.util.Map;
import org.junit.jupiter.api.Test;

class EmtModuleTest {

    public static final class Event {
        public String name;
        public EmtInstant at;
        public EmtTime daily;
    }

    @Test
    void everyVectorInstantThroughJson() throws Exception {
        ObjectMapper stamps = new ObjectMapper().registerModule(new EmtModule(5));
        ObjectMapper defaults = new ObjectMapper().registerModule(new EmtModule());
        ObjectMapper stamps9 = new ObjectMapper().registerModule(new EmtModule(9));
        ObjectMapper stamps14 = new ObjectMapper().registerModule(new EmtModule(EmtModule.LOSSLESS_PRECISION));
        ObjectMapper exact = new ObjectMapper().registerModule(EmtModule.lossless());
        int rows = 0;
        for (JsonNode r : Vectors.root().get("instants")) {
            EmtInstant t = EmtInstant.ofUnixNanos(new BigInteger(r.get("unix_ns").asText()));
            assertEquals('"' + r.get("stamp5").asText() + '"', stamps.writeValueAsString(t));
            assertEquals('"' + r.get("stamp9").asText() + '"', stamps9.writeValueAsString(t));
            assertEquals('"' + r.get("unix_ns").asText() + '"', exact.writeValueAsString(t));
            // Lossless mode round-trips exactly; either mapper reads either form.
            assertEquals(t, exact.readValue(exact.writeValueAsString(t), EmtInstant.class));
            assertEquals(t, stamps.readValue(exact.writeValueAsString(t), EmtInstant.class));
            // The default module writes 18-digit stamps and times, which round-trip exactly.
            String json = defaults.writeValueAsString(t);
            assertEquals('"' + t.formatStamp(18) + '"', json);
            // 14 digits is the shortest lossless form and is read back exactly too.
            assertEquals(t, defaults.readValue(stamps14.writeValueAsString(t), EmtInstant.class));
            assertEquals(t, defaults.readValue(json, EmtInstant.class));
            assertEquals(t.getTime(), defaults.readValue(defaults.writeValueAsString(t.getTime()), EmtTime.class));
            // A five-digit stamp names the containing interval: it reads back as the start of it.
            EmtInstant back = exact.readValue(stamps.writeValueAsString(t), EmtInstant.class);
            assertEquals(EmtInstant.parse(r.get("stamp5").asText()), back);
            assertTrue(back.compareTo(t) <= 0 && back.until(t).toNanos() < 864_000_000L);
            assertEquals('"' + r.get("time5").asText() + '"', stamps.writeValueAsString(t.getTime()));
            rows++;
        }
        assertEquals(6576, rows);
    }

    @Test
    void beansMapsAndStrictness() throws Exception {
        ObjectMapper mapper = new ObjectMapper().findAndRegisterModules();
        Event e = mapper.readValue("{\"name\":\"x\",\"at\":\"2026@346.534\",\"daily\":\"534 EMT\"}", Event.class);
        assertEquals(EmtInstant.parse("2026@346.534"), e.at);
        assertEquals(EmtTime.parse("534emt"), e.daily);
        assertEquals("{\"name\":\"x\",\"at\":\"2026@346.534000000000000000\",\"daily\":\"534.000000000000000emt\"}",
                mapper.writeValueAsString(e));
        assertEquals(e.at, mapper.readValue("\"2026emt346.534\"", EmtInstant.class));
        assertEquals(e.at, mapper.readValue("\"mjd61384.534\"", EmtInstant.class));
        assertEquals(e.at, mapper.readValue("\"1796906937600000000\"", EmtInstant.class));
        assertEquals(EmtInstant.ofUnixNanos(-1), mapper.readValue("\"-1\"", EmtInstant.class));

        Map<EmtInstant, Integer> map = Collections.singletonMap(e.at, 1);
        String json = mapper.writeValueAsString(map);
        assertEquals("{\"2026@346.534000000000000000\":1}", json);
        assertEquals(map, mapper.readValue(json, new TypeReference<Map<EmtInstant, Integer>>() { }));

        // Numbers are refused: no floating-point day counts, and no guessing at units.
        assertThrows(JsonMappingException.class, () -> mapper.readValue("61384.534", EmtInstant.class));
        assertThrows(JsonMappingException.class, () -> mapper.readValue("1796906937600000000", EmtInstant.class));
        assertThrows(JsonMappingException.class, () -> mapper.readValue("534", EmtTime.class));
        for (JsonNode bad : Vectors.root().get("parse_bad")) {
            String quoted = mapper.writeValueAsString(bad.asText());
            assertThrows(JsonMappingException.class, () -> mapper.readValue(quoted, EmtInstant.class), quoted);
        }
        for (JsonNode bad : Vectors.root().get("time_bad")) {
            String quoted = mapper.writeValueAsString(bad.asText());
            assertThrows(JsonMappingException.class, () -> mapper.readValue(quoted, EmtTime.class), quoted);
        }
        assertThrows(JsonMappingException.class, () -> mapper.readValue("\"-\"", EmtInstant.class));
        assertThrows(IllegalArgumentException.class, () -> new EmtModule(19));
    }

    /** The draft-2 `roundtrip` rows through JSON: the default (18 digits) and 14 digits are exact. */
    @Test
    void roundtripVectorsThroughJson() throws Exception {
        ObjectMapper defaults = new ObjectMapper().registerModule(new EmtModule());
        int rows = 0;
        for (JsonNode r : Vectors.root().get("roundtrip")) {
            EmtInstant t = EmtInstant.ofUnixNanos(new BigInteger(r.get("unix_ns").asText()));
            assertEquals('"' + r.get("stamp18").asText() + '"', defaults.writeValueAsString(t));
            assertEquals('"' + r.get("time18").asText() + '"', defaults.writeValueAsString(t.getTime()));
            for (String p : new String[] {"12", "14", "18"}) {
                EmtInstant want = EmtInstant.ofUnixNanos(new BigInteger(r.get("parsed" + p).asText()));
                assertEquals(want, defaults.readValue('"' + r.get("stamp" + p).asText() + '"', EmtInstant.class));
                assertEquals(want, defaults.readValue('"' + r.get("mjd" + p).asText() + '"', EmtInstant.class));
            }
            Map<EmtInstant, Integer> map = Collections.singletonMap(t, 1);
            assertEquals(map, defaults.readValue(defaults.writeValueAsString(map),
                    new TypeReference<Map<EmtInstant, Integer>>() { }));
            rows++;
        }
        assertEquals(407, rows);
    }

    /** Review blocker: a long digit string must be refused at once, not converted (quadratic time). */
    @Test
    void hugeDigitStringsAreRefusedQuickly() throws Exception {
        ObjectMapper mapper = new ObjectMapper().findAndRegisterModules();
        StringBuilder sb = new StringBuilder(5_000_002).append('"');
        for (int i = 0; i < 5_000_000; i++) {
            sb.append('1');
        }
        String huge = sb.append('"').toString();
        long start = System.nanoTime();
        assertThrows(JsonMappingException.class, () -> mapper.readValue(huge, EmtInstant.class));
        // Map keys go through the same reader (Jackson itself caps names at 50 000 characters).
        String key = huge.substring(0, 40_001) + '"';
        assertThrows(JsonMappingException.class, () -> mapper.readValue("{" + key + ":1}",
                new TypeReference<Map<EmtInstant, Integer>>() { }));
        assertTrue(System.nanoTime() - start < 5_000_000_000L, "took too long");

        // The longest Unix-nanosecond strings an Instant can hold still read.
        EmtInstant max = EmtInstant.ofUnixNanos(new BigInteger("31556889864403199999999999"));
        assertEquals(max, mapper.readValue("\"31556889864403199999999999\"", EmtInstant.class));
        assertEquals(EmtInstant.ofUnixNanos(new BigInteger("-31557014167219200000000000")),
                mapper.readValue("\"-31557014167219200000000000\"", EmtInstant.class));
        assertThrows(JsonMappingException.class, () -> mapper.readValue("\"100000000000000000000000000\"", EmtInstant.class));
        // Strict like the rest of the library: no leading zeros, no negative zero.
        assertEquals(EmtInstant.UNIX_EPOCH, mapper.readValue("\"0\"", EmtInstant.class));
        assertThrows(JsonMappingException.class, () -> mapper.readValue("\"01\"", EmtInstant.class));
        assertThrows(JsonMappingException.class, () -> mapper.readValue("\"-0\"", EmtInstant.class));
        assertThrows(JsonMappingException.class, () -> mapper.readValue("\"-01\"", EmtInstant.class));
    }
}
