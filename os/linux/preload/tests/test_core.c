/* Unit tests and a fuzz of the shim's format rewriter, built with the sanitizers.
 * (The shim itself cannot be preloaded together with ASan, so its core is compiled
 * straight into this program with -DEMT_PRELOAD_TEST.) */
#define _GNU_SOURCE 1
#include "emt.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef size_t (*real_strftime_fn)(char *, size_t, const char *, const struct tm *);
int emt_preload_format(char *s, size_t max, const char *fmt, const struct tm *tm, real_strftime_fn real, size_t *written);
char *emt_preload_asctime(const struct tm *tm, char *buf);

static int checks, failures;

static void expect(const char *fmt, const struct tm *tm, const char *want)
{
    char out[256];
    size_t w = 999;
    int handled = emt_preload_format(out, sizeof out, fmt, tm, strftime, &w);
    checks++;
    if (want == NULL) {
        if (handled) {
            failures++;
            fprintf(stderr, "FAIL '%s': rewritten to '%s', should be left alone\n", fmt, out);
        }
        return;
    }
    if (!handled || strcmp(out, want) != 0 || w != strlen(want)) {
        failures++;
        fprintf(stderr, "FAIL '%s': handled=%d got '%s' (%zu) want '%s'\n", fmt, handled, handled ? out : "", w, want);
    }
}

int main(void)
{
    time_t t = 1796906937; /* 2026-12-10T12:48:57Z = 2026@346.53399 */
    struct tm g, l, naive;
    char buf[64];
    size_t n;
    unsigned long long rng = 88172645463325252ULL;
    long it;

    setenv("TZ", "America/Chicago", 1);
    tzset();
    gmtime_r(&t, &g);
    localtime_r(&t, &l);
    naive = l;
    naive.tm_zone = NULL; /* as a program that fills the fields by hand leaves it */
    naive.tm_gmtoff = 0;

    /* complete date and time */
    expect("%Y-%m-%d %H:%M:%S", &g, "2026@346.53399");
    expect("%Y-%m-%d %H:%M:%S", &l, "2026@346.53399"); /* same instant through local fields */
    expect("%Y-%m-%d %H:%M:%S", &naive, "2026@346.53399"); /* hand-built tm is read as local time */
    expect("%Y-%m-%dT%H:%M:%S%z", &l, "2026@346.53399");
    expect("%c", &l, "2026@346.53399");
    expect("%a, %d %b %Y %H:%M:%S %Z", &g, "2026@346.53399");
    expect("[%d/%b/%Y:%H:%M:%S %z] \"GET /\"", &l, "[2026@346.53399] \"GET /\"");
    expect("%b %e %H:%M", &l, "2026@346.533"); /* no seconds: millidays */
    expect("%F %R", &l, "2026@346.533");
    expect("%D %T", &l, "2026@346.53399");
    expect("%x %X", &l, "2026@346.53399");
    expect("log-%Y%m%d-%H%M%S.txt", &g, "log-2026@346.53399.txt");
    expect("%-d.%-m.%Y %_H:%0M", &l, "2026@346.533");
    expect("%Ey %Om %Od %OH %OM", &l, "2026@346.533");
    /* complete date only */
    expect("%Y-%m-%d", &g, "2026@346");
    expect("%F", &l, "2026@346");
    expect("%x", &l, "2026@346");
    expect("%A, %B %e", &l, "2026@346");
    expect("%j/%Y", &l, "2026@346");
    expect("backup-%F.tar", &l, "backup-2026@346.tar");
    /* complete time only */
    expect("%H:%M", &l, "533emt");
    expect("%H:%M:%S", &l, "533.99emt");
    expect("%T", &g, "533.99emt");
    expect("%R", &g, "533emt");
    expect("%I:%M %p", &l, "533emt");
    expect("%r", &l, "533.99emt");
    expect("%X", &l, "533.99emt");
    expect("%a %H:%M", &l, "533emt");
    expect("at %H:%M %Z today", &l, "at 533emt today");
    /* neutral conversions survive around the form */
    expect("%% %F %n%t%%", &l, "% 2026@346 \n\t%");
    expect("%s %F %T %s", &l, "1796906937 2026@346.53399 1796906937");
    /* left alone: nothing, or only components */
    expect("", &l, NULL);
    expect("plain text", &l, NULL);
    expect("%%", &l, NULL);
    expect("%s", &l, NULL);
    expect("%Z", &l, NULL);
    expect("%z", &l, NULL);
    expect("%a", &l, NULL);
    expect("%A", &l, NULL);
    expect("%b", &l, NULL);
    expect("%B %Y", &l, NULL);
    expect("%Y", &l, NULL);
    expect("%H", &l, NULL);
    expect("%M", &l, NULL);
    expect("%S", &l, NULL);
    expect("%p", &l, NULL);
    expect("%d", &l, NULL);
    expect("%m", &l, NULL);
    expect("%U", &l, NULL);
    expect("week %V of %G", &l, NULL);
    expect("%", &l, NULL);
    expect("%5", &l, NULL);
    expect("%E", &l, NULL);
    /* a trailing lone % after a real span is copied */
    expect("%F %", &l, "2026@346 %");

    /* forced precision */
    setenv("EMT_PRELOAD_PRECISION", "9", 1);
    expect("%F %T", &l, "2026@346.533993055");
    expect("%R", &l, "533.993055emt");
    setenv("EMT_PRELOAD_PRECISION", "0", 1);
    expect("%F %T", &l, "2026@346");
    expect("%R", &l, "533emt"); /* a time alone never has fewer than three digits */
    unsetenv("EMT_PRELOAD_PRECISION");

    /* 1 January 2027 is in week-year 2026 */
    {
        time_t ny = 1798761600; /* 2027-01-01T00:00:00Z */
        struct tm x;
        gmtime_r(&ny, &x);
        expect("%Y-%m-%d", &x, "2026@368");
    }

    /* buffer sizes: strftime's contract is 0 when it does not fit, and never a write past max */
    for (n = 0; n <= 20; n++) {
        char *heap = (char *)malloc(n ? n : 1);
        size_t w = 999;
        int handled = emt_preload_format(heap, n, "%F %T", &l, strftime, &w);
        checks++;
        if (!handled || (n >= 15 ? (w != 14 || strcmp(heap, "2026@346.53399") != 0) : w != 0)) {
            failures++;
            fprintf(stderr, "FAIL buffer size %zu: handled=%d w=%zu\n", n, handled, w);
        }
        free(heap);
    }

    /* asctime layout: 24 characters and a newline */
    checks++;
    if (!emt_preload_asctime(&l, buf) || strcmp(buf, "Thu 2026@346.53399      \n") != 0 || strlen(buf) != 25) {
        failures++;
        fprintf(stderr, "FAIL asctime: '%s'\n", buf);
    }
    checks++;
    if (strncmp(buf + 4, "2026@346.533", 12) != 0) {
        failures++;
        fprintf(stderr, "FAIL asctime+4\n");
    }

    /* fuzz: random formats and sizes, each output in an exactly sized heap block */
    for (it = 0; it < 400000; it++) {
        static const char AL[] = "%%%%%%aAbBcCdDeFgGhHIjklmMnpPrRsStTuUVwWxXyYzZ+EO_-0^#0123456789 :/-.[]T";
        char fmt[40];
        size_t len, i, max, w = 0;
        char *heap;
        int handled;
        rng ^= rng << 13;
        rng ^= rng >> 7;
        rng ^= rng << 17;
        len = (size_t)(rng % 24);
        for (i = 0; i < len; i++) {
            rng ^= rng << 13;
            rng ^= rng >> 7;
            rng ^= rng << 17;
            fmt[i] = AL[rng % (sizeof AL - 1)];
        }
        fmt[len] = '\0';
        max = (size_t)((rng >> 20) % 80);
        heap = (char *)malloc(max ? max : 1);
        handled = emt_preload_format(heap, max, fmt, (rng & 1) ? &l : &naive, strftime, &w);
        checks++;
        if (handled && w != 0 && (w >= max || strlen(heap) != w)) {
            failures++;
            fprintf(stderr, "FAIL fuzz '%s' max=%zu w=%zu\n", fmt, max, w);
        }
        free(heap);
    }

    printf("preload core: %d checks, %d failures\n", checks, failures);
    return failures ? 1 : 0;
}
