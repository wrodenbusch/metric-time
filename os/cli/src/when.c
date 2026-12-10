/* emt: parsing of everything a user may type to name an instant, and small shared helpers. */
#include "emtcli.h"

#include <errno.h>
#include <stdarg.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

const char *progname = "emt";

void die(int code, const char *fmt, ...)
{
    va_list ap;
    fprintf(stderr, "%s: ", progname);
    va_start(ap, fmt);
    vfprintf(stderr, fmt, ap);
    va_end(ap);
    fputc('\n', stderr);
    exit(code);
}

void warnx_(const char *fmt, ...)
{
    va_list ap;
    fprintf(stderr, "%s: ", progname);
    va_start(ap, fmt);
    vfprintf(stderr, fmt, ap);
    va_end(ap);
    fputc('\n', stderr);
}

emt_wide_t wide_now(void)
{
    int64_t ns;
    if (emt_now(&ns) != EMT_OK)
        die(EXIT_FAIL, "cannot read the system clock");
    return emt_wide_from_unix_ns(ns);
}

static int seterr(char *err, size_t errsz, const char *fmt, ...)
{
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(err, errsz, fmt, ap);
    va_end(ap);
    return -1;
}

static int isdig(char c) { return c >= '0' && c <= '9'; }

/* exactly n digits at *p -> value, advancing; -1 if not n digits */
static long take_digits(const char **p, int n)
{
    long v = 0;
    int i;
    for (i = 0; i < n; i++) {
        if (!isdig((*p)[i]))
            return -1;
        v = v * 10 + ((*p)[i] - '0');
    }
    *p += n;
    return v;
}

static int days_in_month(int64_t gy, int m)
{
    static const int d[12] = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
    if (m == 2 && ((gy % 4 == 0 && gy % 100 != 0) || gy % 400 == 0))
        return 29;
    return d[m - 1];
}

long local_offset_seconds(emt_wide_t t, char *abbrev, size_t abbrevsz)
{
    int64_t ns, back;
    time_t tt;
    struct tm lt;
    if (abbrev && abbrevsz)
        abbrev[0] = '\0';
    if (emt_wide_to_unix_ns(t, &ns) != EMT_OK || emt_to_time_t(ns, &tt) != EMT_OK || !localtime_r(&tt, &lt))
        return 0;
    if (abbrev)
        strftime(abbrev, abbrevsz, "%Z", &lt);
    /* Portable offset: read the local fields back as if they were UTC. */
    if (emt_from_tm_utc(&lt, &back) != EMT_OK)
        return 0;
    return (long)(back / 1000000000 - (int64_t)tt);
}

int format_iso_local(char *buf, size_t size, emt_wide_t t, int subsec_digits)
{
    long off = local_offset_seconds(t, NULL, 0);
    emt_wide_t shifted;
    char tmp[64];
    int n;
    if (emt_wide_add_ns(t, (int64_t)off * 1000000000, &shifted) != EMT_OK)
        return EMT_ERANGE;
    n = emt_format_iso8601_wide(tmp, sizeof tmp, shifted, subsec_digits);
    if (n < 0)
        return n;
    tmp[n - 1] = '\0'; /* drop the Z */
    return snprintf(buf, size, "%s%c%02ld:%02ld", tmp, off < 0 ? '-' : '+', labs(off) / 3600, labs(off) / 60 % 60);
}

/* HH:MM[:SS[.fffffffff]] at *p -> ns of day, advancing.  -1 on error. */
static int take_clock(const char **p, int64_t *ns_of_day, char *err, size_t errsz)
{
    long h, m, s = 0;
    int64_t frac = 0;
    const char *q = *p;
    h = take_digits(&q, 2);
    if (h < 0 || *q != ':')
        return seterr(err, errsz, "expected HH:MM");
    q++;
    m = take_digits(&q, 2);
    if (m < 0)
        return seterr(err, errsz, "expected HH:MM");
    if (*q == ':') {
        q++;
        s = take_digits(&q, 2);
        if (s < 0)
            return seterr(err, errsz, "expected HH:MM:SS");
        if (*q == '.' || *q == ',') {
            int n = 0;
            int64_t scale = 100000000;
            q++;
            while (isdig(*q)) {
                if (n < 9) {
                    frac += (*q - '0') * scale;
                    scale /= 10;
                }
                n++; /* digits beyond the nanosecond are truncated */
                q++;
            }
            if (n == 0)
                return seterr(err, errsz, "expected digits after the decimal point");
        }
    }
    if (s == 60)
        return seterr(err, errsz, "a leap second (:60) is not representable in Earth Metric Time");
    if (h > 23 || m > 59 || s > 59)
        return seterr(err, errsz, "time of day out of range");
    *ns_of_day = ((int64_t)h * 3600 + m * 60 + s) * 1000000000 + frac;
    *p = q;
    return 0;
}

/* Z | UTC | [+-]HH[:MM] | [+-]HHMM, optionally after one space.  Returns 1 if a zone
 * was read (offset in seconds east), 0 if none, -1 on a malformed one. */
static int take_zone(const char **p, long *offset)
{
    const char *q = *p;
    long h, m = 0;
    int sign;
    if (*q == ' ' && (q[1] == '+' || q[1] == '-' || q[1] == 'Z' || q[1] == 'U'))
        q++;
    if (*q == 'Z') {
        *offset = 0;
        *p = q + 1;
        return 1;
    }
    if (strncmp(q, "UTC", 3) == 0) {
        *offset = 0;
        *p = q + 3;
        return 1;
    }
    if (*q != '+' && *q != '-')
        return 0;
    sign = *q == '-' ? -1 : 1;
    q++;
    h = take_digits(&q, 2);
    if (h < 0)
        return -1;
    if (*q == ':') {
        q++;
        m = take_digits(&q, 2);
        if (m < 0)
            return -1;
    } else if (isdig(*q)) {
        m = take_digits(&q, 2);
        if (m < 0)
            return -1;
    }
    if (h > 23 || m > 59)
        return -1;
    *offset = sign * (h * 3600 + m * 60);
    *p = q;
    return 1;
}

/* local civil time -> instant, through mktime (the only place a time zone is consulted) */
static int local_to_instant(int64_t gy, int mon, int mday, int64_t ns_of_day, emt_wide_t *out, char *err, size_t errsz)
{
    struct tm tm;
    time_t tt;
    int64_t ns;
    memset(&tm, 0, sizeof tm);
    if (gy < 1900 - 30000 || gy > 30000)
        return seterr(err, errsz, "year out of range for local time");
    tm.tm_year = (int)(gy - 1900);
    tm.tm_mon = mon - 1;
    tm.tm_mday = mday;
    tm.tm_hour = (int)(ns_of_day / 3600000000000);
    tm.tm_min = (int)(ns_of_day / 60000000000 % 60);
    tm.tm_sec = (int)(ns_of_day / 1000000000 % 60);
    tm.tm_isdst = -1;
    errno = 0;
    tt = mktime(&tm);
    if (tt == (time_t)-1 && errno)
        return seterr(err, errsz, "cannot convert that local time");
    if (emt_from_time_t(tt, &ns) != EMT_OK || emt_add_ns(ns, ns_of_day % 1000000000, &ns) != EMT_OK)
        return seterr(err, errsz, "local time out of range");
    *out = emt_wide_from_unix_ns(ns);
    return 0;
}

/* The local calendar date at an instant. */
static void local_date(emt_wide_t t, int64_t *gy, int *mon, int *mday)
{
    emt_wide_t s;
    long off = local_offset_seconds(t, NULL, 0);
    if (emt_wide_add_ns(t, (int64_t)off * 1000000000, &s) != EMT_OK)
        s = t;
    emt_civil_from_unix_day(s.unix_day, gy, mon, mday);
}

static int parse_iso(const char *s, int local, emt_wide_t now, when_t *out, char *err, size_t errsz)
{
    const char *p = s;
    int neg = 0, mon = 1, mday = 1, have_date = 0, have_time = 0, z;
    int64_t gy = 0, ns_of_day = 0;
    long offset = 0;

    /* date part? [+-]YYYY...-MM-DD */
    {
        const char *q = p;
        int nd = 0;
        if (*q == '+' || *q == '-') {
            neg = *q == '-';
            q++;
        }
        while (isdig(q[nd]))
            nd++;
        if (nd >= 4 && nd <= 9 && q[nd] == '-' && isdig(q[nd + 1])) {
            long m, d;
            int i;
            for (i = 0; i < nd; i++)
                gy = gy * 10 + (q[i] - '0');
            if (neg)
                gy = -gy;
            q += nd + 1;
            m = take_digits(&q, 2);
            if (m < 0 || *q != '-')
                return seterr(err, errsz, "expected YYYY-MM-DD");
            q++;
            d = take_digits(&q, 2);
            if (d < 0)
                return seterr(err, errsz, "expected YYYY-MM-DD");
            if (m < 1 || m > 12 || d < 1 || d > days_in_month(gy, (int)m))
                return seterr(err, errsz, "no such calendar date");
            mon = (int)m;
            mday = (int)d;
            have_date = 1;
            p = q;
            if (*p == 'T' || *p == 't' || (*p == ' ' && isdig(p[1]) && isdig(p[2]) && p[3] == ':'))
                p++;
            else if (*p != '\0' && *p != 'Z' && *p != ' ' && *p != '+' && *p != '-')
                return seterr(err, errsz, "unexpected text after the date");
        }
    }
    if (isdig(p[0]) && isdig(p[1]) && p[2] == ':') {
        if (take_clock(&p, &ns_of_day, err, errsz))
            return -1;
        have_time = 1;
    }
    if (!have_date && !have_time)
        return seterr(err, errsz, "not a recognised date or time");
    z = take_zone(&p, &offset);
    if (z < 0)
        return seterr(err, errsz, "malformed UTC offset");
    if (*p)
        return seterr(err, errsz, "unexpected trailing text '%s'", p);

    if (!have_date) {
        /* a clock time alone: today, in UTC, in the given offset, or in the local zone */
        emt_wide_t ref = now;
        if (z == 0 && local) {
            local_date(now, &gy, &mon, &mday);
        } else {
            if (emt_wide_add_ns(now, (int64_t)offset * 1000000000, &ref) != EMT_OK)
                ref = now;
            emt_civil_from_unix_day(ref.unix_day, &gy, &mon, &mday);
        }
        out->day_implied = 1;
        out->kind = WHEN_CLOCK;
    } else {
        out->kind = WHEN_ISO;
    }
    if (z == 0 && local)
        return local_to_instant(gy, mon, mday, ns_of_day, &out->t, err, errsz);
    {
        emt_wide_t t;
        if (emt_unix_day_from_civil(gy, mon, mday, &t.unix_day) != EMT_OK)
            return seterr(err, errsz, "'%s': no such date", s);
        t.ns_of_day = ns_of_day;
        if (emt_wide_add_ns(t, -(int64_t)offset * 1000000000, &out->t) != EMT_OK)
            return seterr(err, errsz, "date out of range");
    }
    return 0;
}

static int count_fraction_digits(const char *s)
{
    const char *dot = strchr(s, '.');
    int n = 0;
    if (!dot)
        return 0;
    for (dot++; isdig(*dot); dot++)
        n++;
    return n;
}

static int parse_base(const char *s, int local, emt_wide_t now, when_t *out, char *err, size_t errsz)
{
    int rc;
    int64_t tod;

    out->precision = -1;
    out->day_implied = 0;
    out->ns_of_day = 0;

    if (*s == '\0' || strcmp(s, "now") == 0) {
        out->t = now;
        out->kind = WHEN_NOW;
        return 0;
    }
    rc = emt_parse_url_wide_n(s, strlen(s), &out->t);
    if (rc == EMT_OK) {
        out->kind = (s[0] == 'm' || s[0] == 'M') ? WHEN_MJD : WHEN_STAMP;
        out->precision = count_fraction_digits(s);
        return 0;
    }
    if (rc == EMT_ENODAY)
        return seterr(err, errsz, "'%s': %s (a short week-year ends at day 363, a long one at 370)", s, emt_strerror(rc));
    if (rc == EMT_ERANGE)
        return seterr(err, errsz, "'%s': %s", s, emt_strerror(rc));
    if (emt_parse_time(s, &tod) == EMT_OK) {
        out->t.unix_day = now.unix_day;
        out->t.ns_of_day = tod;
        out->kind = WHEN_TIME;
        out->precision = 3 + count_fraction_digits(s);
        out->day_implied = 1;
        out->ns_of_day = tod;
        return 0;
    }
    {
        /* a date in words (SPEC section 3a): a whole day, read back as its start */
        int64_t wy;
        int wd;
        rc = emt_parse_words(s, &wy, &wd);
        if (rc == EMT_OK) {
            if (emt_fields_to_wide(wy, wd, 0, &out->t) != EMT_OK)
                return seterr(err, errsz, "'%s': %s", s, emt_strerror(EMT_ERANGE));
            out->kind = WHEN_WORDS;
            out->precision = 0;
            return 0;
        }
        if (rc == EMT_ENODAY)
            return seterr(err, errsz, "'%s': %s (a short week-year has no leap week and no day 364)", s, emt_strerror(rc));
        if (rc == EMT_ERANGE)
            return seterr(err, errsz, "'%s': %s", s, emt_strerror(rc));
    }
    if (strncmp(s, "unix:", 5) == 0) {
        /* unix:seconds[.fraction] since the Unix epoch.  Deliberately not date(1)'s '@seconds':
         * '@346.534' is a short stamp, which must never be parsed as anything. */
        const char *p = s + 5;
        int neg = *p == '-', n = 0, nd = 0;
        int64_t sec = 0, frac = 0, scale = 100000000, ns;
        emt_wide_t t;
        if (neg)
            p++;
        while (isdig(*p)) {
            if (sec > 40000000000000)
                return seterr(err, errsz, "'%s': %s", s, emt_strerror(EMT_ERANGE));
            sec = sec * 10 + (*p++ - '0');
            nd++;
        }
        if (!nd)
            return seterr(err, errsz, "'%s': expected unix:SECONDS", s);
        if (*p == '.') {
            p++;
            while (isdig(*p)) {
                if (n++ < 9) {
                    frac += (*p - '0') * scale;
                    scale /= 10;
                }
                p++;
            }
            if (!n)
                return seterr(err, errsz, "'%s': expected digits after the decimal point", s);
        }
        if (*p)
            return seterr(err, errsz, "'%s': expected unix:SECONDS[.FRACTION]", s);
        t.unix_day = sec / 86400;
        t.ns_of_day = (sec % 86400) * 1000000000 + frac;
        if (neg) {
            /* -(day + x) floored */
            ns = t.ns_of_day;
            t.unix_day = -t.unix_day - (ns ? 1 : 0);
            t.ns_of_day = ns ? EMT_NS_PER_DAY - ns : 0;
        }
        if (!emt_wide_valid(t))
            return seterr(err, errsz, "'%s': %s", s, emt_strerror(EMT_ERANGE));
        out->t = t;
        out->kind = WHEN_UNIX;
        return 0;
    }
    if (*s == '@')
        return seterr(err, errsz, "'%s': a short stamp is display-only and is never parsed; write the week-year too (2026%s).\nFor a Unix time write unix:SECONDS", s, s);
    if (parse_iso(s, local, now, out, err, errsz) == 0) {
        if (out->kind == WHEN_CLOCK)
            out->ns_of_day = out->t.ns_of_day;
        return 0;
    }
    {
        char why[160];
        snprintf(why, sizeof why, "%s", err);
        return seterr(err, errsz,
                      "'%s': %s.\nExpected a stamp (2026@346.534), a time alone (534emt), a day count (mjd61384.534),\n"
                      "a date in words (the 11th Thursday of Q4 2026), "
                      "ISO 8601 (2026-12-10T12:48:57Z), a Unix time (unix:1796906937) or 'now', optionally followed by +DURATION (+62.5md, -7d)",
                      s, why);
    }
}

int parse_when(const char *s, int local, emt_wide_t now, when_t *out, char *err, size_t errsz)
{
    size_t len = strlen(s), i;
    char base[128];
    int64_t dur;

    memset(out, 0, sizeof *out);
    if (len >= sizeof base)
        return seterr(err, errsz, "input too long");
    /* a trailing +DURATION / -DURATION: the rightmost sign whose right-hand side is a duration */
    for (i = len; i-- > 0;) {
        if ((s[i] == '+' || s[i] == '-') && emt_parse_duration(s + i + 1, &dur) == EMT_OK) {
            memcpy(base, s, i);
            base[i] = '\0';
            if (parse_base(base, local, now, out, err, errsz))
                return -1;
            if (emt_wide_add_ns(out->t, s[i] == '-' ? -dur : dur, &out->t) != EMT_OK)
                return seterr(err, errsz, "'%s': %s", s, emt_strerror(EMT_ERANGE));
            out->has_offset = 1;
            return 0;
        }
    }
    return parse_base(s, local, now, out, err, errsz);
}

int parse_time_of_day(const char *s, int64_t *ns_of_day, char *err, size_t errsz)
{
    const char *p = s;
    if (emt_parse_time(s, ns_of_day) == EMT_OK)
        return 0;
    if (take_clock(&p, ns_of_day, err, errsz) == 0 && (*p == '\0' || strcmp(p, "Z") == 0 || strcmp(p, " UTC") == 0))
        return 0;
    return seterr(err, errsz, "'%s' is not a time of day (expected e.g. 250emt, 534.12emt or 06:00 UTC)", s);
}

int sleep_until(int64_t unix_ns)
{
    for (;;) {
        int64_t now, left;
        struct timespec ts;
        if (emt_now(&now) != EMT_OK)
            return -1;
        left = unix_ns - now;
        if (left <= 0)
            return 0;
        /* Relative sleeps in bounded slices: portable (no clock_nanosleep on macOS) and it
         * notices a clock that was stepped while we slept. */
        if (left > INT64_C(60000000000))
            left = INT64_C(60000000000);
        ts.tv_sec = (time_t)(left / 1000000000);
        ts.tv_nsec = (long)(left % 1000000000);
        if (nanosleep(&ts, NULL) != 0 && errno != EINTR)
            return -1;
    }
}

void put_shell_quoted(FILE *fp, const char *s)
{
    const char *p;
    int safe = *s != '\0';
    for (p = s; *p; p++)
        if (!((*p >= 'a' && *p <= 'z') || (*p >= 'A' && *p <= 'Z') || isdig(*p) || strchr("_-./=:,+@%", *p)))
            safe = 0;
    if (safe) {
        fputs(s, fp);
        return;
    }
    fputc('\'', fp);
    for (p = s; *p; p++) {
        if (*p == '\'')
            fputs("'\\''", fp);
        else
            fputc(*p, fp);
    }
    fputc('\'', fp);
}

const char *fmt_seconds(char *buf, size_t size, int64_t ns)
{
    uint64_t mag = ns < 0 ? (uint64_t)0 - (uint64_t)ns : (uint64_t)ns;
    snprintf(buf, size, "%s%llu.%03llu s", ns < 0 ? "-" : "+", (unsigned long long)(mag / 1000000000),
             (unsigned long long)(mag / 1000000 % 1000));
    return buf;
}

/* Unix seconds as a signed decimal with `digits` (0..9) fraction digits, truncated toward
 * the past like every EMT form: -0.25 s is "-0.250", not floored seconds plus a fraction. */
const char *fmt_unix_seconds(char *buf, size_t size, emt_wide_t t, int digits)
{
    long long sec = (long long)(t.unix_day * 86400 + t.ns_of_day / 1000000000); /* floor */
    long long sub = (long long)(t.ns_of_day % 1000000000), scale = 1, q;
    int i;
    for (i = digits; i < 9; i++)
        scale *= 10;
    q = sub / scale; /* the fraction in units of 10^-digits, floored */
    if (digits == 0)
        snprintf(buf, size, "%lld", sec);
    else if (sec < 0 && q > 0)
        snprintf(buf, size, "-%lld.%0*lld", -(sec + 1), digits, 1000000000 / scale - q);
    else
        snprintf(buf, size, "%lld.%0*lld", sec, digits, q);
    return buf;
}

const char *exact_time(char *buf, size_t size, int64_t ns_of_day)
{
    int p;
    int64_t back;
    for (p = 3; p <= 18; p++) {
        emt_format_time_of_day(buf, size, ns_of_day, p);
        if (emt_parse_time(buf, &back) == EMT_OK && back == ns_of_day)
            break;
    }
    return buf;
}

const char *exact_stamp(char *buf, size_t size, int64_t unix_ns)
{
    int p;
    int64_t back;
    for (p = 3; p <= 18; p++) {
        emt_format_stamp(buf, size, unix_ns, p);
        if (emt_parse(buf, &back) == EMT_OK && back == unix_ns)
            break;
    }
    return buf;
}
