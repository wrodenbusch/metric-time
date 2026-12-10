/*
 * libemt_preload.so - make unmodified programs print Earth Metric Time.
 *
 * An LD_PRELOAD shim that interposes the C library's time *formatting* functions:
 *
 *     strftime  strftime_l  wcsftime  wcsftime_l  __strftime_l  __wcsftime_l
 *     ctime  ctime_r  asctime  asctime_r
 *
 * It does nothing unless the environment variable EMT_PRELOAD is set to 1 (or
 * "stamp"): preloading it without that variable is a transparent pass-through.
 *
 * It never touches the clock and never changes what time a program *thinks* it is:
 * time(), clock_gettime(), localtime() and friends are left alone.  Only the text
 * that comes out of the formatting functions changes.
 *
 * How a strftime format is rewritten
 *   The date/time conversions of the format are found and classified.  Everything
 *   from the first to the last of them is replaced by ONE Earth Metric Time form;
 *   literal text before and after is kept:
 *
 *     "%Y-%m-%d %H:%M:%S"     -> 2026@346.53399      date + time with seconds: 5 digits
 *     "[%d/%b/%Y:%H:%M %z]"   -> [2026@346.533]      date + time without seconds: 3 digits
 *     "%Y-%m-%d"              -> 2026@346            date only
 *     "%H:%M"                 -> 533emt              time only
 *     "%H:%M:%S"              -> 533.99emt
 *     "%s", "%%", "%Z" alone  -> untouched
 *     "%a", "%B %Y", "%H"     -> untouched: a lone component is not a date or a time
 *
 *   A format is only rewritten if it holds a COMPLETE date (%F, %x, %c, or year+day,
 *   or month+day) or a COMPLETE time (%T, %R, %X, %r, %c, or hour+minute).  Programs
 *   that assemble their own layout and ask the C library for one name at a time
 *   ("%a", "%b") are left alone rather than turned into nonsense.
 *
 *   The instant is recovered from the struct tm as timegm(tm) - tm_gmtoff when the tm
 *   came from localtime()/gmtime() (tm_zone is set), and with mktime() when it was
 *   built by hand (tm_zone is NULL), i.e. it is then read as local time.  struct tm
 *   has no sub-second field, so digits beyond the second are those of the whole second.
 *
 * ctime/asctime return "Www 2026@346.53399" padded with spaces to the classic 24
 * characters plus newline, so programs that chop the string at fixed offsets keep
 * working (and ctime()+4 for 12 characters happens to be the stamp to the milliday).
 *
 * EMT_PRELOAD_ZONE=1 (independent of the above) is a second, odder hook for programs
 * that format time themselves but honour a format string, such as GNU ls and date:
 * localtime()/localtime_r()/gmtime()/gmtime_r() then return a struct tm whose
 * *time-zone abbreviation* (tm_zone) is the stamp of that instant.  Ask such a program
 * for "%Z" and it prints the stamp:   TIME_STYLE=+%Z ls -l     date +%Z
 *
 * Programs named in EMT_PRELOAD_SKIP (colon-separated; default below) are never
 * rewritten by the strftime hook.
 *
 * See README.md for what this cannot reach and why it must never be enabled
 * system-wide.
 */
#ifndef _GNU_SOURCE
#define _GNU_SOURCE 1
#endif

#include "emt.h"
#include "emt_adapters.h"

#include <dlfcn.h>
#include <errno.h>
#include <locale.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <wchar.h>

#define EXPORT __attribute__((visibility("default")))

/* ------------------------------------------------------------------ switches */

/* GNU coreutils carry their own strftime (gnulib) and call the C library's only for
 * single locale-dependent pieces; rewriting those pieces gives half-converted output. */
#define DEFAULT_SKIP "date:ls:dir:vdir:du:stat:pr"

extern char *program_invocation_short_name;

__attribute__((unused)) static int program_skipped(void)
{
    const char *list = getenv("EMT_PRELOAD_SKIP");
    const char *me = program_invocation_short_name;
    size_t n;
    if (!list)
        list = DEFAULT_SKIP;
    if (!me)
        return 0;
    n = strlen(me);
    while (*list) {
        size_t k = strcspn(list, ":");
        if (k == n && memcmp(list, me, n) == 0)
            return 1;
        list += k;
        if (*list == ':')
            list++;
    }
    return 0;
}

__attribute__((unused)) static int enabled(void)
{
    const char *v = getenv("EMT_PRELOAD");
    return v && (strcmp(v, "1") == 0 || strcmp(v, "stamp") == 0) && !program_skipped();
}

__attribute__((unused)) static int zone_enabled(void)
{
    const char *v = getenv("EMT_PRELOAD_ZONE");
    return v && strcmp(v, "1") == 0;
}

/* EMT_PRELOAD_PRECISION=N (0..9) forces the number of fraction digits of stamps. */
static int forced_precision(void)
{
    const char *v = getenv("EMT_PRELOAD_PRECISION");
    if (v && v[0] >= '0' && v[0] <= '9' && v[1] == '\0')
        return v[0] - '0';
    return -1;
}

/* ------------------------------------------------------------------ the core */

enum {
    C_NONE = 0,
    C_DATE = 1,      /* any date component */
    C_TIME = 2,      /* any time-of-day component */
    C_ZONE = 4,
    C_SECONDS = 8,
    C_FULL_DATE = 16, /* a complete date on its own */
    C_FULL_TIME = 32, /* a complete time of day on its own */
    C_GREG_YEAR = 64,
    C_MONTH = 128,
    C_MDAY = 256,    /* day of month or of year */
    C_HOUR = 512,
    C_MINUTE = 1024
};

/* Class of the conversion that starts at fmt (just past the '%'); *len is its length. */
static int classify(const char *fmt, size_t *len)
{
    const char *p = fmt;
    while (*p == '_' || *p == '-' || *p == '0' || *p == '^' || *p == '#' || *p == '+')
        p++;
    while (*p >= '0' && *p <= '9')
        p++;
    if (*p == 'E' || *p == 'O')
        p++;
    if (*p == '\0') {
        *len = (size_t)(p - fmt);
        return C_NONE;
    }
    *len = (size_t)(p - fmt) + 1;
    switch (*p) {
    case 'a': case 'A': case 'u': case 'w': case 'U': case 'V': case 'W':
        return C_DATE;
    case 'b': case 'B': case 'h': case 'm':
        return C_DATE | C_MONTH;
    case 'd': case 'e': case 'j':
        return C_DATE | C_MDAY;
    case 'C': case 'g': case 'G': case 'y': case 'Y':
        return C_DATE | C_GREG_YEAR;
    case 'D': case 'F': case 'x':
        return C_DATE | C_FULL_DATE;
    case 'H': case 'I': case 'k': case 'l':
        return C_TIME | C_HOUR;
    case 'M':
        return C_TIME | C_MINUTE;
    case 'p': case 'P':
        return C_TIME;
    case 'R':
        return C_TIME | C_FULL_TIME;
    case 'S':
        return C_TIME | C_SECONDS;
    case 'T': case 'r': case 'X':
        return C_TIME | C_FULL_TIME | C_SECONDS;
    case 'c':
        return C_DATE | C_TIME | C_FULL_DATE | C_FULL_TIME | C_SECONDS;
    case 'z': case 'Z':
        return C_ZONE;
    default: /* %, n, t, s and anything unknown: not ours */
        return C_NONE;
    }
}

/* The instant a struct tm stands for.
 *   tm_zone set   -> it came from localtime()/gmtime(): timegm(tm) - tm_gmtoff is exact.
 *   tm_zone NULL  -> built by hand (e.g. from a naive date-time): read as local time. */
static int instant_of_tm(const struct tm *tm, int64_t *ns)
{
    int64_t off;
    if (tm->tm_zone == NULL) {
        struct tm copy = *tm;
        time_t t;
        copy.tm_isdst = tm->tm_isdst > 0 ? 1 : tm->tm_isdst == 0 ? 0 : -1;
        errno = 0;
        t = mktime(&copy);
        if (t == (time_t)-1 && errno != 0)
            return -1;
        return emt_from_time_t(t, ns) == EMT_OK ? 0 : -1;
    }
    if (emt_from_tm_utc(tm, ns) != EMT_OK)
        return -1;
    off = (int64_t)tm->tm_gmtoff * INT64_C(1000000000);
    return emt_add_ns(*ns, -off, ns) == EMT_OK ? 0 : -1;
}

typedef size_t (*real_strftime_fn)(char *, size_t, const char *, const struct tm *);

/*
 * Returns 1 if the format was rewritten (then *written is strftime's return value:
 * the length, or 0 if it did not fit), 0 if the caller should use the real function.
 */
#ifdef EMT_PRELOAD_TEST
int emt_preload_format(char *s, size_t max, const char *fmt, const struct tm *tm, real_strftime_fn real, size_t *written);
#else
static
#endif
int emt_preload_format(char *s, size_t max, const char *fmt, const struct tm *tm, real_strftime_fn real, size_t *written)
{
    const char *p, *first = NULL, *last_end = NULL;
    int classes = 0, precision, n;
    char form[EMT_BUFSIZE];
    int64_t ns;
    size_t out = 0;

    if (!s || !fmt || !tm)
        return 0;
    for (p = fmt; *p; p++) {
        size_t len;
        int c;
        if (*p != '%')
            continue;
        c = classify(p + 1, &len);
        if (c != C_NONE) {
            /* a zone on its own never starts a span, but joins one */
            if (!first && c != C_ZONE)
                first = p;
            if (first) {
                classes |= c;
                last_end = p + 1 + len;
            }
        }
        p += len; /* skip the conversion (for "%%" this skips the second %) */
        if (!*p)
            break;
    }
    if (!first)
        return 0;
    {
        int full_date = (classes & C_FULL_DATE) || ((classes & C_MDAY) && (classes & (C_GREG_YEAR | C_MONTH)));
        int full_time = (classes & C_FULL_TIME) || ((classes & C_HOUR) && (classes & C_MINUTE));
        if (!full_date && !full_time)
            return 0; /* lone components: the caller is assembling its own layout */
        classes &= ~(C_DATE | C_TIME);
        classes |= (full_date ? C_DATE : 0) | (full_time ? C_TIME : 0);
    }
    if (instant_of_tm(tm, &ns) != 0)
        return 0;

    precision = forced_precision();
    if (precision < 0)
        precision = (classes & C_SECONDS) ? 5 : 3;
    if ((classes & C_DATE) && (classes & C_TIME))
        n = emt_format_stamp(form, sizeof form, ns, precision);
    else if (classes & C_DATE)
        n = emt_format_date(form, sizeof form, ns);
    else
        n = emt_format_time(form, sizeof form, ns, precision < 3 ? 3 : precision);
    if (n < 0)
        return 0;

    *written = 0; /* strftime's "did not fit" */
#define PUT(ch) \
    do { \
        if (out + 1 >= max) \
            return 1; \
        s[out++] = (ch); \
    } while (0)

    /* literal text and neutral conversions before the span, the form, then the rest */
    for (p = fmt; *p;) {
        if (p == first) {
            int i;
            for (i = 0; i < n; i++)
                PUT(form[i]);
            p = last_end;
            continue;
        }
        if (*p != '%') {
            PUT(*p);
            p++;
            continue;
        }
        {
            size_t len;
            (void)classify(p + 1, &len);
            if (p[1] == '%') {
                PUT('%');
            } else if (p[1] == 'n') {
                PUT('\n');
            } else if (p[1] == 't') {
                PUT('\t');
            } else if (len == 0 || (p[1 + len - 1] == '\0')) {
                PUT('%'); /* a lone trailing % */
            } else {
                /* %s and anything unknown: let the real strftime do just this one */
                char one[40], res[128];
                size_t r, k;
                if (len + 2 > sizeof one || !real)
                    return 0;
                one[0] = '%';
                memcpy(one + 1, p + 1, len);
                one[len + 1] = '\0';
                r = real(res, sizeof res, one, tm);
                for (k = 0; k < r; k++)
                    PUT(res[k]);
            }
            p += 1 + len;
        }
    }
#undef PUT
    if (max == 0)
        return 1;
    s[out] = '\0';
    *written = out;
    return 1;
}

/* "Thu 2026@346.53399      \n": 24 characters and a newline, like asctime's layout. */
#ifdef EMT_PRELOAD_TEST
char *emt_preload_asctime(const struct tm *tm, char *buf);
char *emt_preload_asctime(const struct tm *tm, char *buf)
#else
static char *format_asctime(const struct tm *tm, char *buf)
#endif
{
    static const char *const WD[7] = {"Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"};
    char stamp[EMT_BUFSIZE];
    emt_fields_t f;
    int64_t ns;
    int precision = forced_precision(), n, i;

    if (!tm || !buf || instant_of_tm(tm, &ns) != 0 || emt_fields_from_unix_ns(ns, &f) != EMT_OK)
        return NULL;
    n = emt_format_stamp(stamp, sizeof stamp, ns, precision < 0 ? 5 : precision);
    if (n < 0 || n > 20) {
        errno = EOVERFLOW;
        return NULL;
    }
    memcpy(buf, WD[f.weekday], 3);
    buf[3] = ' ';
    memcpy(buf + 4, stamp, (size_t)n);
    for (i = 4 + n; i < 24; i++)
        buf[i] = ' ';
    buf[24] = '\n';
    buf[25] = '\0';
    return buf;
}

#ifndef EMT_PRELOAD_TEST

/* ------------------------------------------------------------------ the real functions */

#define REAL(ret, name, params) \
    static ret (*real_##name) params; \
    static void resolve_##name(void) \
    { \
        if (!real_##name) \
            *(void **)&real_##name = dlsym(RTLD_NEXT, #name); \
    }

REAL(size_t, strftime, (char *, size_t, const char *, const struct tm *))
REAL(size_t, strftime_l, (char *, size_t, const char *, const struct tm *, locale_t))
REAL(size_t, wcsftime, (wchar_t *, size_t, const wchar_t *, const struct tm *))
REAL(size_t, wcsftime_l, (wchar_t *, size_t, const wchar_t *, const struct tm *, locale_t))
REAL(char *, ctime, (const time_t *))
REAL(char *, ctime_r, (const time_t *, char *))
REAL(char *, asctime, (const struct tm *))
REAL(char *, asctime_r, (const struct tm *, char *))

/* ------------------------------------------------------------------ interposers */

EXPORT size_t strftime(char *s, size_t max, const char *fmt, const struct tm *tm)
{
    size_t w;
    resolve_strftime();
    if (enabled() && emt_preload_format(s, max, fmt, tm, real_strftime, &w))
        return w;
    return real_strftime ? real_strftime(s, max, fmt, tm) : 0;
}

EXPORT size_t strftime_l(char *s, size_t max, const char *fmt, const struct tm *tm, locale_t loc)
{
    size_t w;
    resolve_strftime();
    resolve_strftime_l();
    if (enabled() && emt_preload_format(s, max, fmt, tm, real_strftime, &w))
        return w;
    return real_strftime_l ? real_strftime_l(s, max, fmt, tm, loc) : 0;
}

/* glibc's internal name, which libstdc++ (std::put_time, std::time_put) calls directly */
EXPORT size_t __strftime_l(char *s, size_t max, const char *fmt, const struct tm *tm, locale_t loc)
{
    return strftime_l(s, max, fmt, tm, loc);
}

/* Wide formats go through the narrow core and back.  Anything that does not convert
 * cleanly is handed to the real function untouched. */
static int wide_format(wchar_t *s, size_t max, const wchar_t *fmt, const struct tm *tm, size_t *written)
{
    char nfmt[1024], nout[1024];
    size_t n, w, i;
    mbstate_t st;
    const wchar_t *src = fmt;
    const char *nsrc;

    if (!s || !fmt)
        return 0;
    memset(&st, 0, sizeof st);
    n = wcsrtombs(nfmt, &src, sizeof nfmt - 1, &st);
    if (n == (size_t)-1 || src != NULL)
        return 0;
    nfmt[n] = '\0';
    resolve_strftime();
    if (!emt_preload_format(nout, sizeof nout, nfmt, tm, real_strftime, &w))
        return 0;
    if (w == 0 && nfmt[0] != '\0')
        return 0; /* did not fit our scratch buffer: let the real one handle it */
    memset(&st, 0, sizeof st);
    nsrc = nout;
    i = mbsrtowcs(NULL, &nsrc, 0, &st);
    if (i == (size_t)-1)
        return 0;
    *written = 0;
    if (i + 1 > max)
        return 1; /* does not fit: wcsftime returns 0 */
    memset(&st, 0, sizeof st);
    nsrc = nout;
    mbsrtowcs(s, &nsrc, max, &st);
    s[i] = L'\0';
    *written = i;
    return 1;
}

EXPORT size_t wcsftime(wchar_t *s, size_t max, const wchar_t *fmt, const struct tm *tm)
{
    size_t w;
    resolve_wcsftime();
    if (enabled() && wide_format(s, max, fmt, tm, &w))
        return w;
    return real_wcsftime ? real_wcsftime(s, max, fmt, tm) : 0;
}

EXPORT size_t wcsftime_l(wchar_t *s, size_t max, const wchar_t *fmt, const struct tm *tm, locale_t loc)
{
    size_t w;
    resolve_wcsftime_l();
    if (enabled() && wide_format(s, max, fmt, tm, &w))
        return w;
    return real_wcsftime_l ? real_wcsftime_l(s, max, fmt, tm, loc) : 0;
}

EXPORT size_t __wcsftime_l(wchar_t *s, size_t max, const wchar_t *fmt, const struct tm *tm, locale_t loc)
{
    return wcsftime_l(s, max, fmt, tm, loc);
}

/* time_t -> UTC struct tm through libemt, not through the (interposed) gmtime_r */
static struct tm *utc_tm(const time_t *t, struct tm *tm)
{
    int64_t ns;
    if (emt_from_time_t(*t, &ns) != EMT_OK || emt_to_tm_utc(ns, tm) != EMT_OK)
        return NULL;
    tm->tm_gmtoff = 0;
    tm->tm_zone = "UTC";
    return tm;
}

static char asctime_buf[32]; /* like libc's: one static buffer, not thread-safe by contract */

EXPORT char *asctime_r(const struct tm *tm, char *buf)
{
    resolve_asctime_r();
    if (enabled())
        return format_asctime(tm, buf);
    return real_asctime_r ? real_asctime_r(tm, buf) : NULL;
}

EXPORT char *asctime(const struct tm *tm)
{
    resolve_asctime();
    if (enabled())
        return format_asctime(tm, asctime_buf);
    return real_asctime ? real_asctime(tm) : NULL;
}

EXPORT char *ctime_r(const time_t *t, char *buf)
{
    struct tm tm;
    resolve_ctime_r();
    if (enabled()) {
        if (!t || !utc_tm(t, &tm))
            return NULL;
        return format_asctime(&tm, buf);
    }
    return real_ctime_r ? real_ctime_r(t, buf) : NULL;
}

EXPORT char *ctime(const time_t *t)
{
    struct tm tm;
    resolve_ctime();
    if (enabled()) {
        if (!t || !utc_tm(t, &tm))
            return NULL;
        return format_asctime(&tm, asctime_buf);
    }
    return real_ctime ? real_ctime(t) : NULL;
}

/* ------------------------------------------------------------------ the tm_zone hook */

REAL(struct tm *, localtime_r, (const time_t *, struct tm *))
REAL(struct tm *, localtime, (const time_t *))
REAL(struct tm *, gmtime_r, (const time_t *, struct tm *))
REAL(struct tm *, gmtime, (const time_t *))

/* tm_zone must point at storage that outlives the call.  A per-thread ring of slots:
 * a struct tm kept for longer than ZONE_SLOTS further conversions shows a newer stamp. */
#define ZONE_SLOTS 256
static __thread char zone_ring[ZONE_SLOTS][EMT_BUFSIZE];
static __thread unsigned zone_next;

static struct tm *stamp_into_zone(const time_t *t, struct tm *tm)
{
    int64_t ns;
    int precision = forced_precision();
    char *slot;
    if (!tm || !t || !zone_enabled() || emt_from_time_t(*t, &ns) != EMT_OK)
        return tm;
    slot = zone_ring[zone_next++ % ZONE_SLOTS];
    if (emt_format_stamp(slot, EMT_BUFSIZE, ns, precision < 0 ? 3 : precision) > 0)
        tm->tm_zone = slot;
    return tm;
}

EXPORT struct tm *localtime_r(const time_t *t, struct tm *tm)
{
    resolve_localtime_r();
    return real_localtime_r ? stamp_into_zone(t, real_localtime_r(t, tm)) : NULL;
}

EXPORT struct tm *localtime(const time_t *t)
{
    resolve_localtime();
    return real_localtime ? stamp_into_zone(t, real_localtime(t)) : NULL;
}

EXPORT struct tm *gmtime_r(const time_t *t, struct tm *tm)
{
    resolve_gmtime_r();
    return real_gmtime_r ? stamp_into_zone(t, real_gmtime_r(t, tm)) : NULL;
}

EXPORT struct tm *gmtime(const time_t *t)
{
    resolve_gmtime();
    return real_gmtime ? stamp_into_zone(t, real_gmtime(t)) : NULL;
}

#endif /* !EMT_PRELOAD_TEST */
