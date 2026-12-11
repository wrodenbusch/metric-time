/* SPDX-License-Identifier: MIT OR Apache-2.0 */
/*
 * A fuzz target for every libemt parser, the formatters, templates and dates in words.
 *
 * With -DEMT_LIBFUZZER this file is a libFuzzer / OSS-Fuzz / ClusterFuzzLite target:
 *     clang -fsanitize=fuzzer,address,undefined -DEMT_LIBFUZZER -Iinclude \
 *           tests/fuzz_target.c src/emt.c -o fuzz_target
 * Without it, it has its own deterministic main() that feeds it generated inputs:
 *     fuzz_target [ITERATIONS [SEED]]          (make fuzz runs it under ASan + UBSan)
 *
 * Input layout: byte 0 picks an output buffer size (0..63, or EMT_BUFSIZE), bytes 1..8
 * are an instant (little-endian int64 nanoseconds), byte 9 a form/style/precision, and
 * the rest is both a string for every parser and a template.  Properties checked:
 *   - nothing crashes, overflows or reads or writes out of bounds;
 *   - a formatter's result is either >= 0 and equal to strlen(buf) and < size, or a
 *     negative error with "" in the buffer (when size > 0);
 *   - nothing is written past `size` (canary bytes after the buffer);
 *   - every date in words that is read formats back to the same string.
 */
#include "emt.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define CANARY 0x5a
static long fuzz_failures;

static void bad(const char *what)
{
    fuzz_failures++;
    if (fuzz_failures <= 20)
        fprintf(stderr, "FUZZ FAIL %s\n", what);
#ifdef EMT_LIBFUZZER
    abort();
#endif
}

/* rc and buffer agree, and the canary after `size` bytes is intact */
static void check_out(int rc, const char *buf, size_t size, const char *what)
{
    size_t i;
    for (i = size; i < size + 8; i++)
        if ((unsigned char)buf[i] != CANARY)
            bad(what);
    if (size == 0)
        return;
    if (rc >= 0) {
        if ((size_t)rc >= size || strlen(buf) != (size_t)rc)
            bad(what);
    } else if (buf[0] != '\0') {
        bad(what);
    }
}

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size);

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
    char out[EMT_BUFSIZE + 64 + 8];
    char *s, *tmpl;
    size_t n, osz, i;
    int64_t t = 0, v;
    uint64_t u = 0;
    emt_wide_t w;
    int sel, rc, day;

    if (size < 10)
        return 0;
    osz = data[0] % 65;
    if (osz == 64)
        osz = EMT_BUFSIZE;
    for (i = 0; i < 8; i++)
        u |= (uint64_t)data[1 + i] << (8 * i);
    memcpy(&t, &u, sizeof t);
    sel = data[9];
    n = size - 10;

    /* the string, exactly sized and NOT terminated: an over-read is an ASan error */
    s = (char *)malloc(n ? n : 1);
    tmpl = (char *)malloc(n + 1);
    if (!s || !tmpl) {
        free(s);
        free(tmpl);
        return 0;
    }
    memcpy(s, data + 10, n);
    memcpy(tmpl, data + 10, n);
    tmpl[n] = '\0';

    /* every parser */
    emt_parse_n(s, n, &v);
    emt_parse_wide_n(s, n, &w);
    emt_parse_url_n(s, n, &v);
    emt_parse_url_wide_n(s, n, &w);
    emt_parse_time_n(s, n, &v);
    emt_parse_duration_n(s, n, &v);
    emt_parse_duration_words_n(s, n, &v);
    {
        int64_t wy;
        if (emt_parse_words_n(s, n, &wy, &day) == EMT_OK) {
            /* it reads back: one of the five styles writes exactly this string */
            char again[EMT_BUFSIZE];
            int k, same = 0;
            for (k = EMT_WORDS_DAY; k <= EMT_WORDS_MOON; k++) {
                if (k == EMT_WORDS_DISPLAY)
                    continue;
                rc = emt_words(again, sizeof again, wy, day, (emt_words_style)k);
                if (rc >= 0 && (size_t)rc == n && memcmp(again, s, n) == 0)
                    same = 1;
            }
            /* "Autumn" is read but written "Fall" */
            if (!same) {
                const char *a = NULL;
                for (i = 0; i + 6 <= n; i++)
                    if (memcmp(s + i, "Autumn", 6) == 0)
                        a = s + i;
                if (!a)
                    bad("parse_words accepted a string words() does not write");
            }
        }
    }

    /* the template, with a fuzzed buffer size, and a canary after the buffer */
    memset(out, CANARY, sizeof out);
    rc = emt_format_template(osz ? out : NULL, osz, tmpl, t);
    if (osz)
        check_out(rc, out, osz, "template");

    /* a formatter, a style of words and a duration, chosen by `sel` */
    memset(out, CANARY, sizeof out);
    rc = emt_format(out, osz, (emt_form)(sel % 8), t, (sel / 8) % 21 - 1);
    check_out(rc, out, osz, "format");
    memset(out, CANARY, sizeof out);
    rc = emt_format_words(out, osz, t, (emt_words_style)(sel % 8));
    check_out(rc, out, osz, "words");
    memset(out, CANARY, sizeof out);
    rc = emt_format_duration(out, osz, t, (emt_unit)(sel % 7 - 1), (sel / 4) % 20);
    check_out(rc, out, osz, "duration");
    memset(out, CANARY, sizeof out);
    rc = emt_duration_words(out, osz, t, (emt_unit)(sel % 7 - 1), (emt_duration_style)(sel / 7 % 3), (sel / 3) % 20);
    check_out(rc, out, osz, "duration");
    if (n >= 8) {
        emt_wide_t ww;
        memcpy(&ww.unix_day, data + 10, 8);
        ww.ns_of_day = t;
        memset(out, CANARY, sizeof out);
        rc = emt_format_template_wide(out, osz, tmpl, ww);
        check_out(rc, out, osz, "template_wide");
        memset(out, CANARY, sizeof out);
        rc = emt_format_words_wide(out, osz, ww, (emt_words_style)(sel % 7));
        check_out(rc, out, osz, "words_wide");
    }

    free(s);
    free(tmpl);
    return 0;
}

#ifndef EMT_LIBFUZZER
static uint64_t rng_state;

static uint64_t rnd(void)
{
    rng_state ^= rng_state << 13;
    rng_state ^= rng_state >> 7;
    rng_state ^= rng_state << 17;
    return rng_state;
}

static const char *const SEEDS[] = {
    "%S|%3S|%E|%R|%U|%h|%T|%5T|%C|%J", "%Y %D %m %F %18F %w %W %Q %A %a %L %G", "%I %9I %u%n%t%%",
    "%V %i %q %k %P", "%v", "the 11th Thursday of Q4 2026", "the 1st Monday of Winter 2026",
    "the 11th Thursday of Autumn 2026", "the 50th Thursday of 2026", "Thursday of week 50, 2026",
    "leap Thursday 2026", "2026 day 346", "-0001 day 000", "999999999 day 363", "2026@346.534",
    "mjd61384.534", "534emt", "62.5md", "2cd", "1.5dd", "2 centi", "1 deciday", "0.5 days",
    "moon 13, day 11, 2026", "-1 microday"};
static const char ALPHA[] = "%%%%0123456789SERUhTCJYDmFwWQAaLGIuvntVPqki@.-theofQ dayleapWinterFallAutumn,";

int main(int argc, char **argv)
{
    long iters = argc > 1 ? atol(argv[1]) : 1000000, it;
    uint8_t in[128];

    rng_state = argc > 2 ? (uint64_t)strtoull(argv[2], NULL, 10) : UINT64_C(0x2545F4914F6CDD1D);
    if (!rng_state)
        rng_state = 1;
    for (it = 0; it < iters; it++) {
        size_t len = 10, i, slen;
        uint64_t inst = rnd();
        int m;
        in[0] = (uint8_t)rnd();
        /* instants: mostly ordinary ones, sometimes the int64 extremes */
        switch (rnd() % 4) {
        case 0: inst = (uint64_t)INT64_C(1796906947968000000) + rnd() % UINT64_C(100000000000000000); break;
        case 1: inst = rnd() % 2 ? (uint64_t)INT64_MAX - rnd() % 1000 : (uint64_t)INT64_MIN + rnd() % 1000; break;
        default: break;
        }
        for (i = 0; i < 8; i++)
            in[1 + i] = (uint8_t)(inst >> (8 * i));
        in[9] = (uint8_t)rnd();
        if (rnd() % 4 == 0) {
            slen = (size_t)(rnd() % 48);
            for (i = 0; i < slen; i++)
                in[len + i] = rnd() % 3 ? (uint8_t)ALPHA[rnd() % (sizeof ALPHA - 1)] : (uint8_t)rnd();
        } else {
            const char *seed = SEEDS[rnd() % (sizeof SEEDS / sizeof *SEEDS)];
            slen = strlen(seed);
            memcpy(in + len, seed, slen);
            for (m = (int)(rnd() % 4); m > 0 && slen; m--) {
                size_t pos = (size_t)(rnd() % slen);
                switch (rnd() % 3) {
                case 0: in[len + pos] = (uint8_t)ALPHA[rnd() % (sizeof ALPHA - 1)]; break;
                case 1: memmove(in + len + pos, in + len + pos + 1, slen - pos - 1); slen--; break;
                default:
                    if (slen < 100) {
                        memmove(in + len + pos + 1, in + len + pos, slen - pos);
                        in[len + pos] = (uint8_t)ALPHA[rnd() % (sizeof ALPHA - 1)];
                        slen++;
                    }
                }
            }
        }
        /* a NUL inside would only shorten the template; keep the string and template equal */
        for (i = 0; i < slen; i++)
            if (!in[len + i])
                in[len + i] = '%';
        LLVMFuzzerTestOneInput(in, len + slen);
    }
    printf("fuzz_target: %ld inputs (parsers, formatters, templates, words), %ld failures\n", iters, fuzz_failures);
    return fuzz_failures ? 1 : 0;
}
#endif
