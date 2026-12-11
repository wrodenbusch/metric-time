/* SPDX-License-Identifier: MIT OR Apache-2.0 */
/*
 * A short, deterministic, dependency-free fuzz of the libemt parsers, meant to be
 * run under AddressSanitizer and UndefinedBehaviorSanitizer.
 *
 *   fuzz_parse [ITERATIONS [SEED]]
 *
 * Inputs are random byte strings and mutations of valid forms, held in an exactly
 * sized heap block so that any read past the end is caught.  Properties checked:
 *   - nothing crashes, overflows or reads out of bounds;
 *   - whatever parses formats back (14 and 18 digits) to a string that parses to
 *     exactly the same instant; the same for durations;
 *   - whatever parses is inside the documented range;
 *   - the int64 parser agrees with the wide parser or reports EMT_ERANGE.
 */
#include "emt.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static uint64_t rng_state;

static uint64_t rnd(void)
{
    rng_state ^= rng_state << 13;
    rng_state ^= rng_state >> 7;
    rng_state ^= rng_state << 17;
    return rng_state;
}

static const char *const SEEDS[] = {
    "2026@346.534", "2026@346", "-0044@100.25", "10000@000.1", "2026emt346.53412", "2026%40346.534",
    "mjd61384.534", "MJD 61384.534", "mjd-0.75", "mjd0", "534emt", "534.12emt", "534 EMT",
    "9999@363.999999999999999999", "999999999@370.999999999999999999", "-999999999@000",
    "mjd-365243178575.000000000000000001", "62.5md", "-0.0625d", "10ud", "1677@260.009", "2262@102.991", "2cd", "-1.5dd", "100.000000000001cd"};
static const char ALPHABET[] = "0123456789012345678901234567890123456789@.-+ emtEMTjdJDuc%4\n\t\xc2\xb5\xff";

static long failures;

static void fail(const char *what, const char *s, size_t len)
{
    size_t i;
    failures++;
    if (failures > 20)
        return;
    fprintf(stderr, "FUZZ FAIL %s: \"", what);
    for (i = 0; i < len; i++)
        fprintf(stderr, (s[i] >= 32 && s[i] < 127) ? "%c" : "\\x%02x", (unsigned char)s[i]);
    fprintf(stderr, "\"\n");
}

int main(int argc, char **argv)
{
    long iters = argc > 1 ? atol(argv[1]) : 2000000, it, accepted = 0, accepted_time = 0, accepted_dur = 0;
    char work[96], out[EMT_BUFSIZE];

    rng_state = argc > 2 ? (uint64_t)strtoull(argv[2], NULL, 10) : UINT64_C(0x9E3779B97F4A7C15);
    if (!rng_state)
        rng_state = 1;

    for (it = 0; it < iters; it++) {
        size_t len, i;
        char *s;
        emt_wide_t w, w2, w3;
        int64_t v, tod, dur;
        int rc, rc64, m;

        if (rnd() % 8 == 0) {
            len = (size_t)(rnd() % 40);
            for (i = 0; i < len; i++)
                work[i] = (char)(rnd() % 4 ? ALPHABET[rnd() % (sizeof ALPHABET - 1)] : (char)rnd());
        } else {
            const char *seed = SEEDS[rnd() % (sizeof SEEDS / sizeof *SEEDS)];
            len = strlen(seed);
            memcpy(work, seed, len);
            for (m = (int)(rnd() % 4); m > 0; m--) {
                size_t pos = len ? (size_t)(rnd() % len) : 0;
                switch (rnd() % 4) {
                case 0: /* replace */
                    if (len)
                        work[pos] = ALPHABET[rnd() % (sizeof ALPHABET - 1)];
                    break;
                case 1: /* delete */
                    if (len) {
                        memmove(work + pos, work + pos + 1, len - pos - 1);
                        len--;
                    }
                    break;
                case 2: /* insert */
                    if (len < 60) {
                        memmove(work + pos + 1, work + pos, len - pos);
                        work[pos] = ALPHABET[rnd() % (sizeof ALPHABET - 1)];
                        len++;
                    }
                    break;
                default: /* replace a digit by another digit: stays valid more often */
                    if (len && work[pos] >= '0' && work[pos] <= '9')
                        work[pos] = (char)('0' + rnd() % 10);
                }
            }
        }

        /* exact-size heap copy without a NUL: an over-read is an ASan error */
        s = (char *)malloc(len ? len : 1);
        if (!s)
            return 2;
        memcpy(s, work, len);

        rc = emt_parse_wide_n(s, len, &w);
        rc64 = emt_parse_n(s, len, &v);
        if (rc == EMT_OK) {
            emt_fields_t f;
            accepted++;
            if (!emt_wide_valid(w) || emt_fields_from_wide(w, &f) != EMT_OK)
                fail("accepted instant outside the wide range", s, len);
            if (emt_format_wide(out, sizeof out, EMT_FORM_STAMP, w, 18) < 0 || emt_parse_wide(out, &w2) != EMT_OK ||
                emt_wide_cmp(w2, w) != 0 || emt_format_wide(out, sizeof out, EMT_FORM_STAMP, w, 14) < 0 ||
                emt_parse_wide(out, &w3) != EMT_OK || emt_wide_cmp(w3, w) != 0)
                fail("stamp round trip", s, len);
            if (emt_format_wide(out, sizeof out, EMT_FORM_MJD, w, 18) < 0 || emt_parse_wide(out, &w2) != EMT_OK ||
                emt_wide_cmp(w2, w) != 0 || emt_format_wide(out, sizeof out, EMT_FORM_MJD, w, 14) < 0 ||
                emt_parse_wide(out, &w3) != EMT_OK || emt_wide_cmp(w3, w) != 0)
                fail("mjd round trip", s, len);
            if (rc64 == EMT_OK) {
                if (emt_wide_cmp(emt_wide_from_unix_ns(v), w) != 0)
                    fail("int64 and wide parsers disagree", s, len);
            } else if (rc64 != EMT_ERANGE) {
                fail("int64 parser rejected what the wide parser accepted", s, len);
            }
        } else if (rc64 == EMT_OK) {
            fail("int64 parser accepted what the wide parser rejected", s, len);
        }
        /* the URL parser accepts a superset */
        if (emt_parse_url_wide_n(s, len, &w2) != EMT_OK) {
            if (rc == EMT_OK)
                fail("url parser rejected a plain stamp", s, len);
        } else if (rc == EMT_OK && emt_wide_cmp(w, w2) != 0) {
            fail("url parser disagrees", s, len);
        }
        if (emt_parse_time_n(s, len, &tod) == EMT_OK) {
            accepted_time++;
            if (tod < 0 || tod >= EMT_NS_PER_DAY)
                fail("time of day out of range", s, len);
            if (rc == EMT_OK)
                fail("string accepted both as an instant and as a time alone", s, len);
        }
        if (emt_parse_duration_n(s, len, &dur) == EMT_OK) {
            int64_t back;
            accepted_dur++;
            if (emt_format_duration(out, sizeof out, dur, EMT_UNIT_DAY, 18) < 0 || emt_parse_duration(out, &back) != EMT_OK ||
                back != dur || emt_format_duration(out, sizeof out, dur, EMT_UNIT_MICRODAY, 9) < 0 ||
                emt_parse_duration(out, &back) != EMT_OK || back != dur)
                fail("duration round trip", s, len);
        }
        free(s);
    }
    printf("fuzz_parse: %ld inputs, %ld accepted as instants, %ld as times, %ld as durations, %ld failures\n", iters,
           accepted, accepted_time, accepted_dur, failures);
    return failures ? 1 : 0;
}
