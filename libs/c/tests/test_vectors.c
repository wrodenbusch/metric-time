/* SPDX-License-Identifier: MIT OR Apache-2.0 */
/*
 * Runs libemt against the FULL shared vector file (vectors/vectors.json), flattened
 * to text by tests/vectors_to_txt.py at test time.
 *
 *   test_vectors VECTORS_TXT
 *
 * Every instants row is tested through the extended-range (emt_wide_t) path.  Rows
 * whose unix_ns fits int64_t are tested again through the int64 nanosecond API and
 * the POSIX adapters; the others are counted and reported as skipped for that API.
 */
#define _POSIX_C_SOURCE 200809L
#include "emt.h"
#include "emt_adapters.h"

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static long checks, failures;

static void fail(const char *what, const char *ctx)
{
    failures++;
    if (failures <= 40)
        fprintf(stderr, "FAIL %s [%s]\n", what, ctx);
}

#define CHECK(cond, what, ctx) \
    do { \
        checks++; \
        if (!(cond)) \
            fail(what, ctx); \
    } while (0)

static void check_str(const char *got, const char *want, const char *what, const char *ctx)
{
    checks++;
    if (strcmp(got, want) != 0) {
        failures++;
        if (failures <= 40)
            fprintf(stderr, "FAIL %s [%s]: got '%s' want '%s'\n", what, ctx, got, want);
    }
}

/* Decimal string of any size -> floor-divided (unix_day, ns_of_day).  Test-side bignum:
 * schoolbook division by 86 400e9, digit by digit.  Returns 1 if the value also fits int64. */
static int split_decimal(const char *s, emt_wide_t *w, int64_t *as_i64)
{
    const uint64_t n = (uint64_t)EMT_NS_PER_DAY;
    int neg = *s == '-';
    const char *p = s + neg;
    uint64_t q = 0, rem = 0;
    char *end;
    long long v;
    for (; *p; p++) {
        rem = rem * 10 + (uint64_t)(*p - '0');
        q = q * 10 + rem / n;
        rem %= n;
    }
    if (!neg) {
        w->unix_day = (int64_t)q;
        w->ns_of_day = (int64_t)rem;
    } else if (rem == 0) {
        w->unix_day = -(int64_t)q;
        w->ns_of_day = 0;
    } else {
        w->unix_day = -(int64_t)q - 1;
        w->ns_of_day = (int64_t)(n - rem);
    }
    errno = 0;
    v = strtoll(s, &end, 10);
    if (errno == ERANGE || *end)
        return 0;
    *as_i64 = (int64_t)v;
    return 1;
}

static size_t unhex(const char *h, char *out, size_t cap)
{
    size_t n = 0;
    h++; /* skip 'x' */
    while (h[0] && h[1] && n + 1 < cap) {
        unsigned v;
        sscanf(h, "%2x", &v);
        out[n++] = (char)v;
        h += 2;
    }
    out[n] = '\0';
    return n;
}

/* field by field: the struct has padding, so memcmp would compare garbage */
static int same_fields(const emt_fields_t *a, const emt_fields_t *b)
{
    return a->week_year == b->week_year && a->day == b->day && a->ns_of_day == b->ns_of_day &&
           a->weekday == b->weekday && a->week == b->week && a->quarter == b->quarter &&
           a->leap_week == b->leap_week && a->long_year == b->long_year && a->mjd_day == b->mjd_day;
}

static int split_tabs(char *line, char **f, int max)
{
    int n = 0;
    char *p = line;
    while (n < max) {
        f[n++] = p;
        p = strchr(p, '\t');
        if (!p)
            break;
        *p++ = '\0';
    }
    return n;
}

static long n_instants, n_i64, n_skipped_i64, n_parse_ok, n_parse_bad, n_url, n_time_ok, n_time_bad,
    n_years, n_plus, n_dur, n_fuzz, n_fuzz_ok, n_fuzz_range, n_round, n_round_i64, n_dur_ok, n_dur_ok_range,
    n_dur_bad, n_dur_round, n_spoken, n_words, n_words_bad, n_recur_q, n_recur_y, n_next_q, n_fuzz_words,
    n_units, n_dur_units, n_dur_words, n_dur_words_ok, n_dur_words_bad, n_moons, n_moons_bad, n_fuzz_dwords;

static const struct {
    emt_form form;
    int precision;
} FORMS[14] = {{EMT_FORM_STAMP, 0}, {EMT_FORM_STAMP, 3}, {EMT_FORM_STAMP, 5}, {EMT_FORM_STAMP, 9},
               {EMT_FORM_RESTRICTED, 3}, {EMT_FORM_URL, 3}, {EMT_FORM_SHORT, 3}, {EMT_FORM_TIME, 3},
               {EMT_FORM_TIME, 5}, {EMT_FORM_CLOCK, 3}, {EMT_FORM_CLOCK, 5}, {EMT_FORM_MJD, 0},
               {EMT_FORM_MJD, 3}, {EMT_FORM_MJD, 5}};

static void test_instant(char **f)
{
    const char *ctx = f[1];
    emt_wide_t w, w2, lo;
    emt_fields_t x;
    int64_t ns = 0, back;
    char buf[EMT_BUFSIZE];
    int fits, i, rc;

    n_instants++;
    fits = split_decimal(f[1], &w, &ns);
    CHECK(w.unix_day == atoll(f[10]) - EMT_MJD_UNIX_EPOCH, "unix_day vs mjd_day", ctx);

    rc = emt_fields_from_wide(w, &x);
    CHECK(rc == EMT_OK, "fields_from_wide rc", ctx);
    CHECK(x.week_year == atoll(f[2]), "week_year", ctx);
    CHECK(x.day == atoi(f[3]), "day", ctx);
    CHECK(x.ns_of_day == atoll(f[4]), "ns_of_day", ctx);
    CHECK(x.weekday == atoi(f[5]), "weekday", ctx);
    CHECK(x.week == atoi(f[6]), "week", ctx);
    CHECK(x.quarter == atoi(f[7]), "quarter", ctx);
    CHECK(x.leap_week == atoi(f[8]), "leap_week", ctx);
    CHECK(x.long_year == atoi(f[9]), "long_year", ctx);
    CHECK(x.mjd_day == atoll(f[10]), "mjd_day", ctx);
    CHECK(emt_is_long_year(x.week_year) == atoi(f[9]), "is_long_year", ctx);
    /* draft 6: the 1-based display labels agree with the 0-based fields and with emt_labels */
    {
        emt_labels_t L;
        CHECK(x.iso_week == x.week + 1 && x.iso_weekday == x.weekday + 1, "iso_week/iso_weekday", ctx);
        CHECK(x.quarter_number == (x.leap_week ? 0 : x.quarter + 1), "quarter_number", ctx);
        CHECK(x.week_of_quarter == (x.leap_week ? 0 : (x.day % 91) / 7 + 1), "week_of_quarter", ctx);
        rc = emt_labels(x.week_year, x.day, &L);
        CHECK(rc == EMT_OK && L.iso_week == x.iso_week && L.iso_weekday == x.iso_weekday &&
                  L.quarter_number == x.quarter_number && L.week_of_quarter == x.week_of_quarter &&
                  L.leap_week == x.leap_week && strcmp(L.weekday_name, emt_weekday_name(x.iso_weekday)) == 0,
              "emt_labels agrees with emt_fields_from_wide", ctx);
    }

    rc = emt_fields_to_wide(x.week_year, x.day, x.ns_of_day, &w2);
    CHECK(rc == EMT_OK && emt_wide_cmp(w, w2) == 0, "fields_to_wide round trip", ctx);

    for (i = 0; i < 14; i++) {
        rc = emt_format_wide(buf, sizeof buf, FORMS[i].form, w, FORMS[i].precision);
        CHECK(rc == (int)strlen(f[11 + i]), "format length", ctx);
        check_str(buf, f[11 + i], "format", ctx);
    }

    /* parse(format(t, p)) <= t < parse(format(t, p)) + 10^-p day, for stamp9 (p = 9: 86400 ns). */
    rc = emt_parse_wide(f[14], &lo);
    CHECK(rc == EMT_OK, "parse stamp9", ctx);
    if (rc == EMT_OK) {
        emt_wide_t hi;
        CHECK(emt_wide_cmp(lo, w) <= 0, "parse(stamp9) <= t", ctx);
        CHECK(emt_wide_add_ns(lo, 86400, &hi) == EMT_OK && emt_wide_cmp(w, hi) < 0, "t < parse(stamp9) + 1e-9 d", ctx);
    }
    /* date, restricted, url and mjd5 parse back to the start of their intervals */
    rc = emt_parse_wide(f[11], &lo);
    CHECK(rc == EMT_OK && lo.unix_day == w.unix_day && lo.ns_of_day == 0, "parse(date)", ctx);
    rc = emt_parse_wide(f[15], &lo);
    emt_parse_wide(f[12], &w2);
    CHECK(rc == EMT_OK && emt_wide_cmp(lo, w2) == 0, "parse(restricted3) == parse(stamp3)", ctx);
    rc = emt_parse_url_wide_n(f[16], strlen(f[16]), &lo);
    CHECK(rc == EMT_OK && emt_wide_cmp(lo, w2) == 0, "parse_url(url3) == parse(stamp3)", ctx);
    CHECK(emt_wide_cmp(w2, w) <= 0, "parse(stamp3) <= t", ctx);
    rc = emt_parse_wide(f[24], &lo);
    CHECK(rc == EMT_OK && emt_wide_cmp(lo, w) <= 0 && emt_wide_add_ns(lo, 864000000, &w2) == EMT_OK &&
              emt_wide_cmp(w, w2) < 0, "parse(mjd5) brackets t", ctx);
    {
        int64_t tod;
        rc = emt_parse_time(f[19], &tod);
        CHECK(rc == EMT_OK && tod <= x.ns_of_day && x.ns_of_day < tod + 864000000, "parse_time(time5)", ctx);
    }

    if (!fits) {
        n_skipped_i64++;
        CHECK(emt_wide_to_unix_ns(w, &back) == EMT_ERANGE, "wide_to_unix_ns must report ERANGE", ctx);
        CHECK(emt_parse(f[14], &back) == EMT_ERANGE, "int64 parse must report ERANGE", ctx);
        return;
    }

    /* ---- the int64 nanosecond API ---- */
    n_i64++;
    {
        emt_fields_t y;
        emt_wide_t w3 = emt_wide_from_unix_ns(ns);
        struct timespec ts;
#ifndef _WIN32
        struct timeval tv;
#endif
        struct tm tm, ref;
        int have_ref;
        time_t tt;
        int64_t r;

        CHECK(emt_wide_cmp(w3, w) == 0, "wide_from_unix_ns", ctx);
        CHECK(emt_wide_to_unix_ns(w, &back) == EMT_OK && back == ns, "wide_to_unix_ns", ctx);
        CHECK(emt_fields_from_unix_ns(ns, &y) == EMT_OK && same_fields(&x, &y), "fields_from_unix_ns", ctx);
        CHECK(emt_fields_to_unix_ns(y.week_year, y.day, y.ns_of_day, &back) == EMT_OK && back == ns,
              "fields_to_unix_ns", ctx);
        for (i = 0; i < 14; i++) {
            emt_format(buf, sizeof buf, FORMS[i].form, ns, FORMS[i].precision);
            check_str(buf, f[11 + i], "format (int64)", ctx);
        }
        emt_format_stamp(buf, sizeof buf, ns, 5);
        check_str(buf, f[13], "format_stamp", ctx);
        emt_format_date(buf, sizeof buf, ns);
        check_str(buf, f[11], "format_date", ctx);
        emt_format_restricted(buf, sizeof buf, ns, 3);
        check_str(buf, f[15], "format_restricted", ctx);
        emt_format_url(buf, sizeof buf, ns, 3);
        check_str(buf, f[16], "format_url", ctx);
        emt_format_short(buf, sizeof buf, ns, 3);
        check_str(buf, f[17], "format_short", ctx);
        emt_format_time(buf, sizeof buf, ns, 5);
        check_str(buf, f[19], "format_time", ctx);
        emt_format_clock(buf, sizeof buf, ns, 5);
        check_str(buf, f[21], "format_clock", ctx);
        emt_format_mjd(buf, sizeof buf, ns, 5);
        check_str(buf, f[24], "format_mjd", ctx);
        emt_format_template(buf, sizeof buf, "%3S", ns);
        check_str(buf, f[12], "template %3S", ctx);

        /* 14 or more digits carry a nanosecond instant exactly (the earliest-instant rule) */
        {
            int p;
            for (p = 14; p <= 18; p += 2) {
                emt_format_stamp(buf, sizeof buf, ns, p);
                CHECK(emt_parse(buf, &back) == EMT_OK && back == ns, "parse(format(t, p >= 14)) == t", ctx);
                emt_format_mjd(buf, sizeof buf, ns, p);
                CHECK(emt_parse(buf, &back) == EMT_OK && back == ns, "parse(format_mjd(t, p >= 14)) == t", ctx);
            }
            /* and at any precision: parse(format(t, p)) <= t, format(parse(s), p) == s */
            for (p = 0; p <= 13; p++) {
                char again[EMT_BUFSIZE];
                emt_format_stamp(buf, sizeof buf, ns, p);
                if (emt_parse(buf, &back) == EMT_ERANGE)
                    continue; /* the interval starts before INT64_MIN */
                emt_format_stamp(again, sizeof again, back, p);
                CHECK(back <= ns && strcmp(buf, again) == 0, "format(parse(format(t, p)), p) == format(t, p)", ctx);
            }
        }

        /* adapters, against the C library's own UTC conversion */
        CHECK(emt_to_timespec(ns, &ts) == EMT_OK && emt_from_timespec(&ts, &r) == EMT_OK && r == ns,
              "timespec round trip", ctx);
#ifndef _WIN32
        CHECK(emt_to_timeval(ns, &tv) == EMT_OK && emt_from_timeval(&tv, &r) == EMT_OK && r <= ns && ns - r < 1000,
              "timeval floors to the microsecond", ctx);
#endif
        CHECK(emt_to_time_t(ns, &tt) == EMT_OK && tt == ts.tv_sec, "to_time_t", ctx);
        CHECK(emt_from_time_t(tt, &r) == EMT_OK && r <= ns && ns - r < 1000000000, "from_time_t", ctx);
#ifdef _WIN32
        /* the Windows C runtime's gmtime refuses instants before 1970: compare where it can */
        have_ref = tt >= 0 && gmtime_s(&ref, &tt) == 0;
#else
        have_ref = gmtime_r(&tt, &ref) != NULL;
#endif
        if (!have_ref)
            emt_to_tm_utc(ns, &ref);
        CHECK(emt_to_tm_utc(ns, &tm) == EMT_OK && tm.tm_year == ref.tm_year &&
                  tm.tm_mon == ref.tm_mon && tm.tm_mday == ref.tm_mday && tm.tm_hour == ref.tm_hour &&
                  tm.tm_min == ref.tm_min && tm.tm_sec == ref.tm_sec && tm.tm_wday == ref.tm_wday &&
                  tm.tm_yday == ref.tm_yday && tm.tm_isdst == 0,
              "to_tm_utc == gmtime_r", ctx);
        CHECK(emt_from_tm_utc(&tm, &r) == EMT_OK && r == (int64_t)tt * 1000000000, "from_tm_utc", ctx);
    }
}

int main(int argc, char **argv)
{
    static char line[4096], s[2048];
    FILE *fp;
    char *f[32];

    if (argc != 2) {
        fprintf(stderr, "usage: %s VECTORS_TXT\n", argv[0]);
        return 2;
    }
    fp = fopen(argv[1], "r");
    if (!fp) {
        perror(argv[1]);
        return 2;
    }
    while (fgets(line, sizeof line, fp)) {
        int nf;
        size_t len = strlen(line), sl;
        emt_wide_t w, want;
        int64_t v, i64;
        int rc, fits;

        if (len && line[len - 1] == '\n')
            line[--len] = '\0';
        nf = split_tabs(line, f, 32);
        switch (line[0]) {
        case 'I':
            if (nf != 25) {
                fail("instant row has wrong column count", line);
                break;
            }
            test_instant(f);
            break;
        case 'P':
        case 'U':
            sl = unhex(f[1], s, sizeof s);
            fits = split_decimal(f[2], &want, &i64);
            rc = line[0] == 'P' ? emt_parse_wide_n(s, sl, &w) : emt_parse_url_wide_n(s, sl, &w);
            CHECK(rc == EMT_OK && emt_wide_cmp(w, want) == 0, "parse_ok (wide)", s);
            rc = line[0] == 'P' ? emt_parse(s, &v) : emt_parse_url(s, &v);
            if (fits)
                CHECK(rc == EMT_OK && v == i64, "parse_ok (int64)", s);
            else
                CHECK(rc == EMT_ERANGE, "parse_ok beyond int64 must be ERANGE", s);
            if (line[0] == 'P')
                n_parse_ok++;
            else
                n_url++;
            break;
        case 'B':
            sl = unhex(f[1], s, sizeof s);
            rc = emt_parse_wide_n(s, sl, &w);
            CHECK(rc == EMT_ESYNTAX || rc == EMT_ENODAY, "parse_bad must be rejected (wide)", s);
            rc = emt_parse_n(s, sl, &v);
            CHECK(rc == EMT_ESYNTAX || rc == EMT_ENODAY, "parse_bad must be rejected (int64)", s);
            n_parse_bad++;
            break;
        case 'T':
            sl = unhex(f[1], s, sizeof s);
            rc = emt_parse_time_n(s, sl, &v);
            CHECK(rc == EMT_OK && v == atoll(f[2]), "time_ok", s);
            n_time_ok++;
            break;
        case 'X':
            sl = unhex(f[1], s, sizeof s);
            CHECK(emt_parse_time_n(s, sl, &v) == EMT_ESYNTAX, "time_bad must be rejected", s);
            n_time_bad++;
            break;
        case 'Y': {
            int64_t start = 0;
            CHECK(emt_year_start(atoll(f[1]), &start) == EMT_OK && start == atoll(f[2]), "year_start", f[1]);
            CHECK(emt_year_length(atoll(f[1])) == atoi(f[3]), "year_length", f[1]);
            CHECK(emt_is_long_year(atoll(f[1])) == (atoi(f[3]) == 371), "is_long_year", f[1]);
            n_years++;
            break;
        }
        case 'A': {
            int64_t ry = 0;
            int rd = 0, clamped = -1;
            rc = emt_plus_years(atoll(f[1]), atoi(f[2]), atoll(f[3]), EMT_CLAMP, &ry, &rd, &clamped);
            CHECK(rc == EMT_OK && ry == atoll(f[4]) && rd == atoi(f[5]) && clamped == atoi(f[6]), "plus_years clamp", f[1]);
            rc = emt_plus_years(atoll(f[1]), atoi(f[2]), atoll(f[3]), EMT_REJECT, &ry, &rd, &clamped);
            if (atoi(f[6]))
                CHECK(rc == EMT_ENODAY, "plus_years reject mode must fail when clamping", f[1]);
            else
                CHECK(rc == EMT_OK && ry == atoll(f[4]) && rd == atoi(f[5]), "plus_years reject mode", f[1]);
            n_plus++;
            break;
        }
        case 'D': {
            static const struct {
                emt_unit u;
                int p;
            } C[5] = {{EMT_UNIT_DAY, 3}, {EMT_UNIT_DAY, 6}, {EMT_UNIT_MILLIDAY, 1}, {EMT_UNIT_MILLIDAY, 0}, {EMT_UNIT_MICRODAY, 0}};
            int i;
            v = atoll(f[1]);
            for (i = 0; i < 5; i++) {
                emt_format_duration(s, sizeof s, v, C[i].u, C[i].p);
                check_str(s, f[2 + i], "duration", f[1]);
            }
            n_dur++;
            break;
        }
        case 'R': { /* roundtrip: stamp/mjd at 12, 14, 18 digits -> parsed12/14/18; time18 */
            static const int P[3] = {12, 14, 18};
            emt_wide_t t;
            int k, tfits;
            if (nf != 12) {
                fail("roundtrip row has wrong column count", line);
                break;
            }
            tfits = split_decimal(f[1], &t, &i64);
            for (k = 0; k < 3; k++) {
                char again[EMT_BUFSIZE];
                int64_t wi;
                int wfits = split_decimal(f[4 + 3 * k], &want, &wi);
                rc = emt_parse_wide(f[2 + 3 * k], &w);
                CHECK(rc == EMT_OK && emt_wide_cmp(w, want) == 0, "roundtrip stamp -> parsed", f[2 + 3 * k]);
                rc = emt_parse_wide(f[3 + 3 * k], &w);
                CHECK(rc == EMT_OK && emt_wide_cmp(w, want) == 0, "roundtrip mjd -> parsed", f[3 + 3 * k]);
                /* format(parse(s), p) == s, for both forms; and the vector's own strings come from unix_ns */
                emt_format_wide(again, sizeof again, EMT_FORM_STAMP, want, P[k]);
                check_str(again, f[2 + 3 * k], "format(parse(stamp), p) == stamp", f[1]);
                emt_format_wide(again, sizeof again, EMT_FORM_MJD, want, P[k]);
                check_str(again, f[3 + 3 * k], "format(parse(mjd), p) == mjd", f[1]);
                emt_format_wide(again, sizeof again, EMT_FORM_STAMP, t, P[k]);
                check_str(again, f[2 + 3 * k], "format(unix_ns, p) == stamp", f[1]);
                emt_format_wide(again, sizeof again, EMT_FORM_MJD, t, P[k]);
                check_str(again, f[3 + 3 * k], "format_mjd(unix_ns, p) == mjd", f[1]);
                if (wfits) {
                    CHECK(emt_parse(f[2 + 3 * k], &v) == EMT_OK && v == wi, "roundtrip stamp (int64)", f[2 + 3 * k]);
                    CHECK(emt_parse(f[3 + 3 * k], &v) == EMT_OK && v == wi, "roundtrip mjd (int64)", f[3 + 3 * k]);
                } else {
                    CHECK(emt_parse(f[2 + 3 * k], &v) == EMT_ERANGE, "roundtrip beyond int64 must be ERANGE", f[2 + 3 * k]);
                }
            }
            rc = emt_parse_time(f[11], &v);
            CHECK(rc == EMT_OK && v == t.ns_of_day, "time18 -> ns of day", f[11]);
            emt_format_time_of_day(s, sizeof s, t.ns_of_day, 18);
            check_str(s, f[11], "format_time(…, 18) == time18", f[1]);
            n_round++;
            n_round_i64 += tfits;
            break;
        }
        case 'G': { /* duration_ok */
            char *end;
            long long wantns;
            sl = unhex(f[1], s, sizeof s);
            errno = 0;
            wantns = strtoll(f[2], &end, 10);
            rc = emt_parse_duration_n(s, sl, &v);
            if (errno == ERANGE) {
                CHECK(rc == EMT_ERANGE, "duration beyond int64 ns must be ERANGE", s);
                n_dur_ok_range++;
            } else {
                CHECK(rc == EMT_OK && v == (int64_t)wantns, "duration_ok", s);
            }
            n_dur_ok++;
            break;
        }
        case 'H':
            sl = unhex(f[1], s, sizeof s);
            CHECK(emt_parse_duration_n(s, sl, &v) == EMT_ESYNTAX, "duration_bad must be rejected", s);
            n_dur_bad++;
            break;
        case 'Q': { /* duration_roundtrip: d18, d14, md15, ud12, d6 and what each parses to */
            static const struct {
                emt_unit u;
                int p;
            } C[5] = {{EMT_UNIT_DAY, 18}, {EMT_UNIT_DAY, 14}, {EMT_UNIT_MILLIDAY, 15}, {EMT_UNIT_MICRODAY, 12}, {EMT_UNIT_DAY, 6}};
            int k;
            int64_t ns = atoll(f[1]);
            for (k = 0; k < 5; k++) {
                emt_format_duration(s, sizeof s, ns, C[k].u, C[k].p);
                check_str(s, f[2 + 2 * k], "duration format", f[1]);
                rc = emt_parse_duration(f[2 + 2 * k], &v);
                CHECK(rc == EMT_OK && v == atoll(f[3 + 2 * k]), "duration parse", f[2 + 2 * k]);
                if (k < 4)
                    CHECK(v == ns, "duration round trip is exact", f[2 + 2 * k]);
                /* format(parse(s)) == s */
                if (rc == EMT_OK) {
                    char again[EMT_BUFSIZE];
                    emt_format_duration(again, sizeof again, v, C[k].u, C[k].p);
                    check_str(again, f[2 + 2 * k], "format(parse(duration)) == duration", f[1]);
                }
            }
            n_dur_round++;
            break;
        }
        case 'S':
            rc = emt_spoken(s, sizeof s, atoi(f[1]));
            CHECK(rc == (int)strlen(f[2]), "spoken length", f[1]);
            check_str(s, f[2], "spoken", f[1]);
            n_spoken++;
            break;
        case 'W': { /* words: labels, the six written styles, and parse_words back */
            static const emt_words_style ST[6] = {EMT_WORDS_DAY, EMT_WORDS_QUARTER, EMT_WORDS_SEASON,
                                                  EMT_WORDS_YEAR, EMT_WORDS_WEEK, EMT_WORDS_DISPLAY};
            emt_labels_t L;
            int64_t wy = atoll(f[1]), py;
            int day = atoi(f[2]), pd, k;
            char want_s[256], ctx[64];
            if (nf != 15) {
                fail("words row has wrong column count", line);
                break;
            }
            snprintf(ctx, sizeof ctx, "%s day %s", f[1], f[2]);
            rc = emt_labels(wy, day, &L);
            CHECK(rc == EMT_OK && L.iso_week == atoi(f[3]) && L.iso_weekday == atoi(f[4]) &&
                      L.quarter_number == atoi(f[5]) && L.week_of_quarter == atoi(f[6]) &&
                      strcmp(L.weekday_name, f[7]) == 0 && L.leap_week == atoi(f[8]),
                  "labels", ctx);
            for (k = 0; k < 6; k++) {
                emt_wide_t t;
                char got2[EMT_BUFSIZE];
                size_t wl = unhex(f[9 + k], want_s, sizeof want_s);
                rc = emt_words(s, EMT_BUFSIZE, wy, day, ST[k]);
                CHECK(rc == (int)wl, "words length", ctx);
                check_str(s, want_s, "words", ctx);
                /* the same through an instant, at a time of day that must not matter */
                emt_fields_to_wide(wy, day, EMT_NS_PER_DAY - 1, &t);
                emt_format_words_wide(got2, sizeof got2, t, ST[k]);
                check_str(got2, want_s, "format_words_wide", ctx);
                if (ST[k] == EMT_WORDS_DISPLAY) {
                    CHECK(emt_parse_words(want_s, &py, &pd) == EMT_ESYNTAX, "display line is not read", ctx);
                    continue;
                }
                rc = emt_parse_words_n(want_s, wl, &py, &pd);
                CHECK(rc == EMT_OK && py == wy && pd == day, "parse_words(words(d)) == d", want_s);
                if (ST[k] == EMT_WORDS_SEASON && strstr(want_s, " of Fall ")) {
                    char autumn[256];
                    char *at = strstr(want_s, " of Fall ");
                    snprintf(autumn, sizeof autumn, "%.*s of Autumn %s", (int)(at - want_s), want_s, at + 9);
                    rc = emt_parse_words(autumn, &py, &pd);
                    CHECK(rc == EMT_OK && py == wy && pd == day, "parse_words accepts Autumn", autumn);
                }
            }
            n_words++;
            break;
        }
        case 'V': { /* words_bad */
            int64_t py;
            int pd;
            sl = unhex(f[1], s, sizeof s);
            rc = emt_parse_words_n(s, sl, &py, &pd);
            CHECK(rc == EMT_ESYNTAX || rc == EMT_ENODAY, "words_bad must be rejected", s);
            n_words_bad++;
            break;
        }
        case 'K': { /* recur_quarter */
            int d = -1;
            rc = emt_nth_weekday_of_quarter(atoll(f[1]), atoi(f[2]), atoi(f[3]), atoi(f[4]), &d);
            CHECK(rc == EMT_OK && d == atoi(f[5]), "nth_weekday_of_quarter", line + 2);
            n_recur_q++;
            break;
        }
        case 'Z': { /* recur_year */
            int d = -1;
            rc = emt_nth_weekday_of_year(atoll(f[1]), atoi(f[2]), atoi(f[3]), &d);
            CHECK(rc == EMT_OK && d == atoi(f[4]), "nth_weekday_of_year", line + 2);
            n_recur_y++;
            break;
        }
        case 'N': { /* next_quarterly: through int64 ns and through emt_wide_t */
            emt_wide_t a, got;
            int64_t ai, wi;
            split_decimal(f[1], &a, &ai);
            fits = split_decimal(f[4], &want, &wi);
            rc = emt_next_quarterly_wide(a, atoi(f[2]), atoi(f[3]), &got);
            CHECK(rc == EMT_OK && emt_wide_cmp(got, want) == 0, "next_quarterly (wide)", f[1]);
            if (fits) {
                rc = emt_next_quarterly(ai, atoi(f[2]), atoi(f[3]), &v);
                CHECK(rc == EMT_OK && v == wi, "next_quarterly (int64)", f[1]);
            }
            n_next_q++;
            break;
        }
        case 'u': { /* units: the five constants */
            static const struct {
                const char *name, *sym;
                int64_t ns;
            } U[5] = {{"DAY", "d", EMT_DAY}, {"DECIDAY", "dd", EMT_DECIDAY}, {"CENTIDAY", "cd", EMT_CENTIDAY},
                      {"MILLIDAY", "md", EMT_MILLIDAY}, {"MICRODAY", "ud", EMT_MICRODAY}};
            int k, found = 0;
            for (k = 0; k < 5; k++)
                if (strcmp(U[k].name, f[1]) == 0) {
                    found = 1;
                    CHECK(strcmp(U[k].sym, f[2]) == 0 && U[k].ns == atoll(f[3]), "unit constant", f[1]);
                    rc = emt_parse_duration((sprintf(s, "1%s", f[2]), s), &v);
                    CHECK(rc == EMT_OK && v == U[k].ns, "1<symbol> parses to the constant", s);
                }
            CHECK(found, "unknown unit name in vectors", f[1]);
            n_units++;
            break;
        }
        case 'e': { /* duration_units: dd and cd at three precisions, and what each parses to */
            static const struct {
                emt_unit u;
                int p;
            } C[6] = {{EMT_UNIT_DECIDAY, 0}, {EMT_UNIT_DECIDAY, 3}, {EMT_UNIT_DECIDAY, 13},
                      {EMT_UNIT_CENTIDAY, 0}, {EMT_UNIT_CENTIDAY, 2}, {EMT_UNIT_CENTIDAY, 12}};
            int k;
            int64_t ns = atoll(f[1]);
            if (nf != 14) {
                fail("duration_units row has wrong column count", line);
                break;
            }
            for (k = 0; k < 6; k++) {
                emt_format_duration(s, sizeof s, ns, C[k].u, C[k].p);
                check_str(s, f[2 + 2 * k], "duration format dd/cd", f[1]);
                rc = emt_parse_duration(f[2 + 2 * k], &v);
                CHECK(rc == EMT_OK && v == atoll(f[3 + 2 * k]), "duration parse dd/cd", f[2 + 2 * k]);
            }
            n_dur_units++;
            break;
        }
        case 'o': { /* duration_words: auto, cd0, cd2, dd1, d3, md0, ud0, each short and formal */
            static const struct {
                emt_unit u;
                int p;
            } C[7] = {{EMT_UNIT_AUTO, 0}, {EMT_UNIT_CENTIDAY, 0}, {EMT_UNIT_CENTIDAY, 2}, {EMT_UNIT_DECIDAY, 1},
                      {EMT_UNIT_DAY, 3}, {EMT_UNIT_MILLIDAY, 0}, {EMT_UNIT_MICRODAY, 0}};
            int k, st;
            int64_t ns = atoll(f[1]), back, direct;
            char want_s[256];
            if (nf != 16) {
                fail("duration_words row has wrong column count", line);
                break;
            }
            for (k = 0; k < 7; k++)
                for (st = 0; st < 2; st++) {
                    size_t wl = unhex(f[2 + 2 * k + st], want_s, sizeof want_s);
                    rc = emt_duration_words(s, EMT_BUFSIZE, ns, C[k].u, (emt_duration_style)st, C[k].p);
                    CHECK(rc == (int)wl, "duration_words length", f[1]);
                    check_str(s, want_s, "duration_words", f[1]);
                    /* it reads back to what the plain duration with the same digits parses to */
                    if (rc > 0) {
                        char plain[EMT_BUFSIZE];
                        const char *sp = strchr(want_s, ' ');
                        static const char *const SYM[7] = {NULL, "cd", "cd", "dd", "d", "md", "ud"};
                        const char *sym = SYM[k];
                        if (!sym) /* auto: the unit is in the name */
                            sym = strstr(sp, "deci") ? "dd" : strstr(sp, "centi") ? "cd" : strstr(sp, "milli") ? "md"
                                : strstr(sp, "micro") ? "ud" : "d";
                        sprintf(plain, "%.*s%s", (int)(sp - want_s), want_s, sym);
                        CHECK(emt_parse_duration(plain, &direct) == EMT_OK &&
                                  emt_parse_duration_words_n(want_s, wl, &back) == EMT_OK && back == direct,
                              "parse_duration_words(duration_words(ns))", want_s);
                    }
                }
            n_dur_words++;
            break;
        }
        case 'g': { /* duration_words_ok */
            char *end;
            long long wantns;
            sl = unhex(f[1], s, sizeof s);
            errno = 0;
            wantns = strtoll(f[2], &end, 10);
            rc = emt_parse_duration_words_n(s, sl, &v);
            if (errno == ERANGE)
                CHECK(rc == EMT_ERANGE, "duration words beyond int64 ns must be ERANGE", s);
            else
                CHECK(rc == EMT_OK && v == (int64_t)wantns, "duration_words_ok", s);
            n_dur_words_ok++;
            break;
        }
        case 'h':
            sl = unhex(f[1], s, sizeof s);
            CHECK(emt_parse_duration_words_n(s, sl, &v) == EMT_ESYNTAX, "duration_words_bad must be rejected", s);
            n_dur_words_bad++;
            break;
        case 'm': { /* moons: labels and the moon style, read back */
            emt_labels_t L;
            emt_fields_t x;
            emt_wide_t t;
            int64_t wy = atoll(f[1]), py;
            int day = atoi(f[2]), pd;
            char want_s[128];
            size_t wl = unhex(f[5], want_s, sizeof want_s);
            rc = emt_labels(wy, day, &L);
            CHECK(rc == EMT_OK && L.moon == atoi(f[3]) && L.day_of_moon == atoi(f[4]), "moon labels", line + 2);
            CHECK(emt_fields_to_wide(wy, day, 12345, &t) == EMT_OK && emt_fields_from_wide(t, &x) == EMT_OK &&
                      x.moon == L.moon && x.day_of_moon == L.day_of_moon,
                  "moon fields", line + 2);
            rc = emt_words(s, EMT_BUFSIZE, wy, day, EMT_WORDS_MOON);
            CHECK(rc == (int)wl, "moon words length", line + 2);
            check_str(s, want_s, "moon words", line + 2);
            rc = emt_parse_words_n(want_s, wl, &py, &pd);
            CHECK(rc == EMT_OK && py == wy && pd == day, "parse_words(moon words)", want_s);
            n_moons++;
            break;
        }
        case 'n': {
            int64_t py;
            int pd;
            sl = unhex(f[1], s, sizeof s);
            rc = emt_parse_words_n(s, sl, &py, &pd);
            CHECK(rc == EMT_ESYNTAX || rc == EMT_ENODAY, "moons_bad must be rejected", s);
            n_moons_bad++;
            break;
        }
        case 'F': { /* differential fuzz against the reference implementation */
            int is_time = f[2][0] == 't' || f[2][0] == 'd';
            sl = unhex(f[1], s, sizeof s);
            w.unix_day = 0;
            if (f[2][0] == 'x') { /* parse_duration_words */
                rc = emt_parse_duration_words_n(s, sl, &w.ns_of_day);
                n_fuzz_dwords++;
            } else if (f[2][0] == 'w') { /* parse_words: (week_year, day) in the two number columns */
                int pd = 0;
                rc = emt_parse_words_n(s, sl, &w.unix_day, &pd);
                w.ns_of_day = pd;
                n_fuzz_words++;
            } else if (f[2][0] == 'd')
                rc = emt_parse_duration_n(s, sl, &w.ns_of_day);
            else if (is_time)
                rc = emt_parse_time_n(s, sl, &w.ns_of_day);
            else if (f[2][0] == 'u')
                rc = emt_parse_url_wide_n(s, sl, &w);
            else
                rc = emt_parse_wide_n(s, sl, &w);
            n_fuzz++;
            if (f[3][0] == 'E') {
                CHECK(rc != EMT_OK, "fuzz: reference rejects, C accepted", f[1]);
            } else if (f[3][0] == 'R') {
                CHECK(rc == EMT_ERANGE, "fuzz: beyond the C range must be ERANGE", f[1]);
                n_fuzz_range++;
            } else {
                CHECK(rc == EMT_OK && w.unix_day == atoll(f[4]) && w.ns_of_day == atoll(f[5]),
                      "fuzz: reference accepts, C differs", f[1]);
                n_fuzz_ok++;
            }
            break;
        }
        default:
            fail("unknown line type", line);
        }
    }
    fclose(fp);

    printf("instants        %ld rows (all fields, 14 written forms, parse-back) via emt_wide_t\n", n_instants);
    printf("  int64 ns API  %ld rows tested, %ld rows SKIPPED (outside int64 nanoseconds, 1677..2262)\n", n_i64,
           n_skipped_i64);
    printf("parse_ok %ld  parse_bad %ld  parse_url_ok %ld  time_ok %ld  time_bad %ld\n", n_parse_ok, n_parse_bad,
           n_url, n_time_ok, n_time_bad);
    printf("years %ld  plus_years %ld  durations %ld\n", n_years, n_plus, n_dur);
    printf("roundtrip %ld rows (%ld inside int64 ns)  duration_ok %ld (%ld beyond int64 ns: ERANGE asserted)\n", n_round,
           n_round_i64, n_dur_ok, n_dur_ok_range);
    printf("duration_bad %ld  duration_roundtrip %ld  spoken %ld\n", n_dur_bad, n_dur_round, n_spoken);
    printf("words %ld (labels, 6 styles each, read back)  words_bad %ld  recur_quarter %ld  recur_year %ld  "
           "next_quarterly %ld\n", n_words, n_words_bad, n_recur_q, n_recur_y, n_next_q);
    printf("units %ld  duration_units %ld  duration_words %ld (14 forms each, read back)  duration_words_ok %ld  "
           "duration_words_bad %ld  moons %ld  moons_bad %ld\n", n_units, n_dur_units, n_dur_words, n_dur_words_ok,
           n_dur_words_bad, n_moons, n_moons_bad);
    if (n_fuzz)
        printf("differential fuzz vs reference: %ld cases (%ld accepted, %ld beyond C range, %ld rejected)\n", n_fuzz,
               n_fuzz_ok, n_fuzz_range, n_fuzz - n_fuzz_ok - n_fuzz_range);
    if (n_fuzz_words)
        printf("  of which parse_words: %ld cases, parse_duration_words: %ld cases\n", n_fuzz_words, n_fuzz_dwords);
    printf("%ld checks, %ld failures\n", checks, failures);
    if (n_instants == 0 || n_parse_ok == 0 || n_years == 0 || n_round == 0 || n_dur_ok == 0 || n_dur_bad == 0 ||
        n_dur_round == 0 || n_spoken == 0 || n_words == 0 || n_words_bad == 0 || n_recur_q == 0 || n_recur_y == 0 ||
        n_next_q == 0 || n_units == 0 || n_dur_units == 0 || n_dur_words == 0 || n_dur_words_ok == 0 ||
        n_dur_words_bad == 0 || n_moons == 0 || n_moons_bad == 0) {
        fprintf(stderr, "vector file looks empty\n");
        return 1;
    }
    return failures ? 1 : 0;
}
