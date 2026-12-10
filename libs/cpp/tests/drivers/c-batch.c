/*
 * Batch driver for libs/c (libemt) -- see PROTOCOL.md.
 *
 * EMT_C_API=wide (default): instants go through emt_wide_t, the library's widest entry point.
 * EMT_C_API=int64: the everyday int64_t-nanosecond functions; an instant that does not fit
 * int64, or a library EMT_ERANGE from an int64 function, is UNSUPPORTED (the type's limit).
 *
 * native: unix_ns -> emt_to_timespec -> emt_from_timespec -> emt_format(STAMP, 18). The adapters take
 * int64 nanoseconds, so an instant outside int64 cannot reach them and answers ERR.
 *
 * The only arithmetic here turns the request's decimal unix_ns into the library's own
 * (unix_day, ns_of_day) pair and back, with __int128 (|unix_ns| < 1e26 in the protocol).
 */
#define _POSIX_C_SOURCE 200809L
#include "emt.h"
#include "emt_adapters.h"

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef __int128 i128;
static int wide_api = 1;

static int parse_i128(const char *s, i128 *out) {
    int neg = 0;
    i128 v = 0;
    if (*s == '-') { neg = 1; s++; }
    if (!*s) return 0;
    for (; *s; s++) {
        if (*s < '0' || *s > '9') return 0;
        if (v > (i128)1e30) return 0;
        v = v * 10 + (*s - '0');
    }
    *out = neg ? -v : v;
    return 1;
}

static void print_i128(i128 v) {
    char b[64];
    int i = 63, neg = v < 0;
    b[i] = 0;
    if (v == 0) b[--i] = '0';
    while (v) { int d = (int)(v % 10); if (d < 0) d = -d; b[--i] = (char)('0' + d); v /= 10; }
    if (neg) b[--i] = '-';
    fputs(b + i, stdout);
}

static int fits64(i128 v) { return v >= INT64_MIN && v <= INT64_MAX; }

static emt_wide_t to_wide(i128 ns) {
    i128 ns_day = (i128)EMT_NS_PER_DAY;
    i128 d = ns / ns_day, r = ns % ns_day;
    if (r < 0) { r += ns_day; d -= 1; }
    emt_wide_t w = { (int64_t)d, (int64_t)r };
    return w;
}

static i128 from_wide(emt_wide_t w) { return (i128)w.unix_day * EMT_NS_PER_DAY + w.ns_of_day; }

/* Answer for a library error code. */
static void err(int rc) { puts(wide_api || rc != EMT_ERANGE ? "ERR" : "UNSUPPORTED"); }

static int form_of(const char *s, emt_form *f, int *date) {
    static const struct { const char *n; emt_form f; } t[] = {
        {"stamp", EMT_FORM_STAMP}, {"restricted", EMT_FORM_RESTRICTED}, {"url", EMT_FORM_URL},
        {"short", EMT_FORM_SHORT}, {"time", EMT_FORM_TIME}, {"clock", EMT_FORM_CLOCK}, {"mjd", EMT_FORM_MJD}};
    *date = !strcmp(s, "date");
    if (*date) return 1;
    for (size_t i = 0; i < sizeof t / sizeof t[0]; i++)
        if (!strcmp(s, t[i].n)) { *f = t[i].f; return 1; }
    return 0;
}

static void answer(char **a, int n) {
    char buf[256];
    const char *op = a[0];
    i128 x, y, z;
    int rc;
    if (!strcmp(op, "format") && n == 4) {
        emt_form f = EMT_FORM_STAMP;
        int date;
        i128 p;
        if (!form_of(a[1], &f, &date) || !parse_i128(a[2], &p) || !parse_i128(a[3], &x)) { puts("ERR"); return; }
        if (p < -1000 || p > 1000) { puts("ERR"); return; }
        if (wide_api) {
            /* emt.h: "precision 0 gives the date" -- the wide API's date form */
            rc = date ? emt_format_wide(buf, sizeof buf, EMT_FORM_STAMP, to_wide(x), 0)
                      : emt_format_wide(buf, sizeof buf, f, to_wide(x), (int)p);
        } else {
            if (!fits64(x)) { puts("UNSUPPORTED"); return; }
            rc = date ? emt_format_date(buf, sizeof buf, (int64_t)x)
                      : emt_format(buf, sizeof buf, f, (int64_t)x, (int)p);
        }
        if (rc < 0) err(rc); else puts(buf);
    } else if ((!strcmp(op, "parse") || !strcmp(op, "parseurl")) && n == 2) {
        int url = op[5] == 'u';
        size_t len = strlen(a[1]);
        if (wide_api) {
            emt_wide_t w;
            rc = url ? emt_parse_url_wide_n(a[1], len, &w) : emt_parse_wide_n(a[1], len, &w);
            if (rc < 0) err(rc); else { print_i128(from_wide(w)); putchar('\n'); }
        } else {
            int64_t v;
            rc = url ? emt_parse_url_n(a[1], len, &v) : emt_parse_n(a[1], len, &v);
            if (rc < 0) err(rc); else printf("%lld\n", (long long)v);
        }
    } else if (!strcmp(op, "time") && n == 2) {
        int64_t v;
        rc = emt_parse_time_n(a[1], strlen(a[1]), &v);
        if (rc < 0) err(rc); else printf("%lld\n", (long long)v);
    } else if (!strcmp(op, "fields") && n == 2) {
        emt_fields_t f;
        if (!parse_i128(a[1], &x)) { puts("ERR"); return; }
        if (wide_api) rc = emt_fields_from_wide(to_wide(x), &f);
        else if (!fits64(x)) { puts("UNSUPPORTED"); return; }
        else rc = emt_fields_from_unix_ns((int64_t)x, &f);
        if (rc < 0) { err(rc); return; }
        printf("%lld %d %lld %d %d %d %d %d %lld\n", (long long)f.week_year, f.day, (long long)f.ns_of_day,
               f.weekday, f.week, f.quarter, f.leap_week ? 1 : 0, f.long_year ? 1 : 0, (long long)f.mjd_day);
    } else if (!strcmp(op, "duration") && n == 4) {
        emt_unit u;
        if (!strcmp(a[1], "d")) u = EMT_UNIT_DAY;
        else if (!strcmp(a[1], "md")) u = EMT_UNIT_MILLIDAY;
        else if (!strcmp(a[1], "ud")) u = EMT_UNIT_MICRODAY;
        else { puts("ERR"); return; }
        if (!parse_i128(a[2], &y) || !parse_i128(a[3], &x) || y < -1000 || y > 1000) { puts("ERR"); return; }
        if (!fits64(x)) { puts("UNSUPPORTED"); return; }
        rc = emt_format_duration(buf, sizeof buf, (int64_t)x, u, (int)y);
        if (rc < 0) puts("ERR"); else puts(buf);
    } else if (!strcmp(op, "parseduration") && n == 2) {
        int64_t v;
        rc = emt_parse_duration_n(a[1], strlen(a[1]), &v);
        if (rc < 0) puts("ERR"); else printf("%lld\n", (long long)v);
    } else if (!strcmp(op, "spoken") && n == 2) {
        if (!parse_i128(a[1], &x)) { puts("ERR"); return; }
        if (x < -2147483647 || x > 2147483647) { puts("UNSUPPORTED"); return; }
        rc = emt_spoken(buf, sizeof buf, (int)x);
        if (rc < 0) puts("ERR"); else puts(buf);
    } else if (!strcmp(op, "plusyears") && n == 4) {
        emt_overflow m;
        if (!strcmp(a[3], "clamp")) m = EMT_CLAMP;
        else if (!strcmp(a[3], "error")) m = EMT_REJECT;
        else { puts("ERR"); return; }
        if (!parse_i128(a[1], &x) || !parse_i128(a[2], &y)) { puts("ERR"); return; }
        if (!fits64(y)) { puts("UNSUPPORTED"); return; }
        if (wide_api) {
            emt_wide_t w;
            rc = emt_wide_add_years(to_wide(x), (int64_t)y, m, &w);
            if (rc < 0) err(rc); else { print_i128(from_wide(w)); putchar('\n'); }
        } else {
            int64_t v;
            if (!fits64(x)) { puts("UNSUPPORTED"); return; }
            rc = emt_add_years((int64_t)x, (int64_t)y, m, &v);
            if (rc < 0) err(rc); else printf("%lld\n", (long long)v);
        }
    } else if (!strcmp(op, "yearinfo") && n == 2) {
        int64_t start;
        if (!parse_i128(a[1], &x)) { puts("ERR"); return; }
        if (!fits64(x)) { puts("UNSUPPORTED"); return; }
        rc = emt_year_start((int64_t)x, &start);
        if (rc < 0) { puts("ERR"); return; }
        rc = emt_year_length((int64_t)x);
        if (rc < 0) { puts("ERR"); return; }
        printf("%lld %d\n", (long long)start, rc);
    } else if (!strcmp(op, "fromfields") && n == 4) {
        if (!parse_i128(a[1], &x) || !parse_i128(a[2], &y) || !parse_i128(a[3], &z)) { puts("ERR"); return; }
        if (!fits64(x) || !fits64(z) || y < -2147483647 || y > 2147483647) { puts("UNSUPPORTED"); return; }
        if (wide_api) {
            emt_wide_t w;
            rc = emt_fields_to_wide((int64_t)x, (int)y, (int64_t)z, &w);
            if (rc < 0) err(rc); else { print_i128(from_wide(w)); putchar('\n'); }
        } else {
            int64_t v;
            rc = emt_fields_to_unix_ns((int64_t)x, (int)y, (int64_t)z, &v);
            if (rc < 0) err(rc); else printf("%lld\n", (long long)v);
        }
    } else if (!strcmp(op, "native") && n == 2) {
        struct timespec ts;
        int64_t back;
        if (!parse_i128(a[1], &x) || !fits64(x)) { puts("ERR"); return; }
        if ((rc = emt_to_timespec((int64_t)x, &ts)) < 0 || (rc = emt_from_timespec(&ts, &back)) < 0
            || (rc = emt_format(buf, sizeof buf, EMT_FORM_STAMP, back, 18)) < 0) { puts("ERR"); return; }
        puts(buf);
    } else {
        puts("ERR");
    }
}

int main(void) {
    const char *api = getenv("EMT_C_API");
    char *line = NULL;
    size_t cap = 0;
    ssize_t len;
    wide_api = !(api && !strcmp(api, "int64"));
    while ((len = getline(&line, &cap, stdin)) != -1) {
        char *a[8];
        int n = 0;
        if (len && line[len - 1] == '\n') line[--len] = 0;
        a[n++] = line;
        for (char *p = line; *p; p++)
            if (*p == '\t') { *p = 0; if (n < 8) a[n++] = p + 1; else n = 9; }
        if (n > 8) puts("ERR"); else answer(a, n);
    }
    free(line);
    return 0;
}
