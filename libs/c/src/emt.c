/* SPDX-License-Identifier: MIT OR Apache-2.0 */
/*
 * libemt core.  Portable C99; no allocation, no floating point, no libc beyond <string.h>.
 * A port of reference/emt_ref.py.  All divisions on possibly-negative values go
 * through floordiv()/floormod(): C's / and % truncate toward zero.
 */
#include "emt.h"

#include <string.h>

#define NS_PER_DAY EMT_NS_PER_DAY

/* ---------- integer helpers ---------- */

static int64_t floordiv(int64_t a, int64_t b)
{
    int64_t q = a / b;
    if ((a % b != 0) && ((a < 0) != (b < 0)))
        q--;
    return q;
}

static int64_t floormod(int64_t a, int64_t b)
{
    int64_t r = a % b;
    if (r != 0 && ((r < 0) != (b < 0)))
        r += b;
    return r;
}

static const uint64_t POW10[19] = {
    UINT64_C(1), UINT64_C(10), UINT64_C(100), UINT64_C(1000), UINT64_C(10000),
    UINT64_C(100000), UINT64_C(1000000), UINT64_C(10000000), UINT64_C(100000000),
    UINT64_C(1000000000), UINT64_C(10000000000), UINT64_C(100000000000),
    UINT64_C(1000000000000), UINT64_C(10000000000000), UINT64_C(100000000000000),
    UINT64_C(1000000000000000), UINT64_C(10000000000000000),
    UINT64_C(100000000000000000), UINT64_C(1000000000000000000)};

static int is_digit(char c) { return c >= '0' && c <= '9'; }

static int checked_add(int64_t a, int64_t b, int64_t *out)
{
    if ((b > 0 && a > INT64_MAX - b) || (b < 0 && a < INT64_MIN - b))
        return EMT_ERANGE;
    *out = a + b;
    return EMT_OK;
}

static int checked_mul(int64_t a, int64_t b, int64_t *out)
{
    if (a == 0 || b == 0) {
        *out = 0;
        return EMT_OK;
    }
    if (a > 0) {
        if (b > 0 ? a > INT64_MAX / b : b < INT64_MIN / a)
            return EMT_ERANGE;
    } else {
        if (b > 0 ? a < INT64_MIN / b : b < INT64_MAX / a)
            return EMT_ERANGE;
    }
    *out = a * b;
    return EMT_OK;
}

const char *emt_version(void) { return EMT_VERSION_STRING; }

const char *emt_strerror(int err)
{
    switch (err) {
    case EMT_OK: return "ok";
    case EMT_EINVAL: return "invalid argument";
    case EMT_ERANGE: return "outside the representable range";
    case EMT_ESYNTAX: return "not an Earth Metric Time string";
    case EMT_ENODAY: return "no such day in that week-year";
    case EMT_ENOSPC: return "buffer too small";
    case EMT_ESYS: return "system call failed";
    default: return "unknown error";
    }
}

/* ---------- a tiny bounded string writer ---------- */

typedef struct {
    char *buf;
    size_t size;
    size_t len; /* characters wanted so far; may exceed size */
} writer;

static void w_init(writer *w, char *buf, size_t size)
{
    w->buf = buf;
    w->size = size;
    w->len = 0;
}

static void w_char(writer *w, char c)
{
    if (w->buf && w->len + 1 < w->size)
        w->buf[w->len] = c;
    w->len++;
}

static void w_mem(writer *w, const char *s, size_t n)
{
    size_t i;
    for (i = 0; i < n; i++)
        w_char(w, s[i]);
}

static void w_str(writer *w, const char *s) { w_mem(w, s, strlen(s)); }

/* Unsigned decimal, zero-padded to at least `width` digits. */
static void w_u64(writer *w, uint64_t v, int width)
{
    char tmp[20];
    int n = 0;
    do {
        tmp[n++] = (char)('0' + (int)(v % 10));
        v /= 10;
    } while (v);
    while (width-- > n)
        w_char(w, '0');
    while (n)
        w_char(w, tmp[--n]);
}

static void w_i64(writer *w, int64_t v, int width)
{
    uint64_t u = v < 0 ? (uint64_t)0 - (uint64_t)v : (uint64_t)v;
    if (v < 0)
        w_char(w, '-');
    w_u64(w, u, width);
}

static int w_finish(writer *w)
{
    if (!w->buf || w->size == 0)
        return EMT_ENOSPC;
    if (w->len + 1 > w->size) {
        w->buf[0] = '\0';
        return EMT_ENOSPC;
    }
    w->buf[w->len] = '\0';
    return (int)w->len;
}

static int w_fail(char *buf, size_t size, int err)
{
    if (buf && size)
        buf[0] = '\0';
    return err;
}

/* ---------- proleptic Gregorian calendar ---------- */

/* Unchecked forms for internal callers, which stay far inside the limits below. */
static int64_t days_from_civil(int64_t greg_year, int month, int mday)
{
    int64_t y = greg_year - (month <= 2);
    int64_t era = floordiv(y, 400);
    int64_t yoe = y - era * 400;
    int64_t doy = (153 * (int64_t)(month + (month > 2 ? -3 : 9)) + 2) / 5 + mday - 1;
    int64_t doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    return era * 146097 + doe - 719468;
}

static void civil_from_days(int64_t unix_day, int64_t *greg_year, int *month, int *mday)
{
    int64_t z = unix_day + 719468;
    int64_t era = floordiv(z, 146097);
    int64_t doe = z - era * 146097;
    int64_t yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    int64_t doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    int64_t mp = (5 * doy + 2) / 153;
    int m = (int)(mp < 10 ? mp + 3 : mp - 9);
    if (greg_year)
        *greg_year = yoe + era * 400 + (m <= 2);
    if (month)
        *month = m;
    if (mday)
        *mday = (int)(doy - (153 * mp + 2) / 5 + 1);
}

static int days_in_month(int64_t greg_year, int month)
{
    static const int DAYS[12] = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
    int leap = floormod(greg_year, 4) == 0 && (floormod(greg_year, 100) != 0 || floormod(greg_year, 400) == 0);
    return DAYS[month - 1] + (month == 2 && leap);
}

int emt_unix_day_from_civil(int64_t greg_year, int month, int mday, int64_t *unix_day)
{
    if (!unix_day || month < 1 || month > 12 || mday < 1)
        return EMT_EINVAL;
    if (greg_year < -EMT_CIVIL_YEAR_LIMIT || greg_year > EMT_CIVIL_YEAR_LIMIT)
        return EMT_ERANGE;
    if (mday > days_in_month(greg_year, month))
        return EMT_EINVAL;
    *unix_day = days_from_civil(greg_year, month, mday);
    return EMT_OK;
}

int emt_civil_from_unix_day(int64_t unix_day, int64_t *greg_year, int *month, int *mday)
{
    if (unix_day < -EMT_CIVIL_DAY_LIMIT || unix_day > EMT_CIVIL_DAY_LIMIT)
        return EMT_ERANGE;
    civil_from_days(unix_day, greg_year, month, mday);
    return EMT_OK;
}

static int weekday_of_unix_day(int64_t unix_day) { return (int)floormod(unix_day + 3, 7); }

static int week_year_ok(int64_t wy) { return wy >= EMT_WEEK_YEAR_MIN && wy <= EMT_WEEK_YEAR_MAX; }

/* No range check: callers guarantee |week_year| is small enough not to overflow. */
static int64_t year_start(int64_t week_year)
{
    int64_t jan4 = days_from_civil(week_year, 1, 4);
    return jan4 - weekday_of_unix_day(jan4);
}

static int year_length(int64_t week_year)
{
    return (int)(year_start(week_year + 1) - year_start(week_year));
}

int emt_year_start(int64_t week_year, int64_t *unix_day)
{
    if (!unix_day)
        return EMT_EINVAL;
    if (!week_year_ok(week_year))
        return EMT_ERANGE;
    *unix_day = year_start(week_year);
    return EMT_OK;
}

int emt_year_length(int64_t week_year)
{
    if (!week_year_ok(week_year))
        return EMT_ERANGE;
    return year_length(week_year);
}

int emt_is_long_year(int64_t week_year)
{
    int n = emt_year_length(week_year);
    return n < 0 ? n : n == 371;
}

/* ---------- instants ---------- */

/* floormod, not ns - day * N: at INT64_MIN the product day * N does not fit. */
emt_wide_t emt_wide_from_unix_ns(int64_t unix_ns)
{
    emt_wide_t t;
    t.unix_day = floordiv(unix_ns, NS_PER_DAY);
    t.ns_of_day = floormod(unix_ns, NS_PER_DAY);
    return t;
}

int emt_wide_valid(emt_wide_t t)
{
    return t.ns_of_day >= 0 && t.ns_of_day < NS_PER_DAY && t.unix_day >= EMT_WIDE_UNIX_DAY_MIN &&
           t.unix_day <= EMT_WIDE_UNIX_DAY_MAX;
}

int emt_wide_cmp(emt_wide_t a, emt_wide_t b)
{
    if (a.unix_day != b.unix_day)
        return a.unix_day < b.unix_day ? -1 : 1;
    if (a.ns_of_day != b.ns_of_day)
        return a.ns_of_day < b.ns_of_day ? -1 : 1;
    return 0;
}

int emt_wide_to_unix_ns(emt_wide_t t, int64_t *unix_ns)
{
    int64_t base;
    if (!unix_ns)
        return EMT_EINVAL;
    if (t.ns_of_day < 0 || t.ns_of_day >= NS_PER_DAY)
        return EMT_EINVAL;
    if (t.unix_day > 106751 || t.unix_day < -106752)
        return EMT_ERANGE;
    if (t.unix_day >= 0) {
        base = t.unix_day * NS_PER_DAY;
        return checked_add(base, t.ns_of_day, unix_ns);
    }
    /* (day + 1) * N + (ns - N): both terms are representable. */
    base = (t.unix_day + 1) * NS_PER_DAY;
    return checked_add(base, t.ns_of_day - NS_PER_DAY, unix_ns);
}

/* ---------- fields ---------- */

int emt_fields_from_wide(emt_wide_t t, emt_fields_t *out)
{
    int wd;
    int64_t wy;
    if (!out)
        return EMT_EINVAL;
    if (t.ns_of_day < 0 || t.ns_of_day >= NS_PER_DAY)
        return EMT_EINVAL;
    if (!emt_wide_valid(t))
        return EMT_ERANGE;
    wd = weekday_of_unix_day(t.unix_day);
    civil_from_days(t.unix_day - wd + 3, &wy, NULL, NULL); /* this week's Thursday */
    if (!week_year_ok(wy))
        return EMT_ERANGE;
    out->week_year = wy;
    out->day = (int)(t.unix_day - year_start(wy));
    out->ns_of_day = t.ns_of_day;
    out->weekday = wd;
    out->week = out->day / 7;
    out->quarter = out->day / 91;
    out->leap_week = out->day >= 364;
    out->long_year = year_length(wy) == 371;
    out->mjd_day = t.unix_day + EMT_MJD_UNIX_EPOCH;
    out->iso_week = out->week + 1;
    out->iso_weekday = wd + 1;
    out->quarter_number = out->leap_week ? 0 : out->quarter + 1;
    out->week_of_quarter = out->leap_week ? 0 : (out->day % 91) / 7 + 1;
    out->moon = out->leap_week ? 0 : out->day / 28 + 1;
    out->day_of_moon = out->leap_week ? 0 : out->day % 28 + 1;
    return EMT_OK;
}

int emt_fields_from_unix_ns(int64_t unix_ns, emt_fields_t *out)
{
    return emt_fields_from_wide(emt_wide_from_unix_ns(unix_ns), out);
}

int emt_fields_to_wide(int64_t week_year, int day, int64_t ns_of_day, emt_wide_t *out)
{
    if (!out)
        return EMT_EINVAL;
    if (!week_year_ok(week_year))
        return EMT_ERANGE;
    if (day < 0 || day >= year_length(week_year))
        return EMT_ENODAY;
    if (ns_of_day < 0 || ns_of_day >= NS_PER_DAY)
        return EMT_EINVAL;
    out->unix_day = year_start(week_year) + day;
    out->ns_of_day = ns_of_day;
    return EMT_OK;
}

int emt_fields_to_unix_ns(int64_t week_year, int day, int64_t ns_of_day, int64_t *unix_ns)
{
    emt_wide_t t;
    int rc;
    if (!unix_ns)
        return EMT_EINVAL;
    rc = emt_fields_to_wide(week_year, day, ns_of_day, &t);
    return rc ? rc : emt_wide_to_unix_ns(t, unix_ns);
}

/* ---------- arithmetic ---------- */

int emt_plus_years(int64_t week_year, int day, int64_t n, emt_overflow mode, int64_t *out_week_year,
                   int *out_day, int *clamped)
{
    int64_t y;
    int len;
    if (!out_week_year || !out_day)
        return EMT_EINVAL;
    if (!week_year_ok(week_year))
        return EMT_ERANGE;
    if (day < 0 || day >= year_length(week_year))
        return EMT_ENODAY;
    if (checked_add(week_year, n, &y) != EMT_OK || !week_year_ok(y))
        return EMT_ERANGE;
    len = year_length(y);
    if (clamped)
        *clamped = 0;
    if (day >= len) {
        if (mode != EMT_CLAMP)
            return EMT_ENODAY;
        day = 363;
        if (clamped)
            *clamped = 1;
    }
    *out_week_year = y;
    *out_day = day;
    return EMT_OK;
}

int emt_wide_add_years(emt_wide_t t, int64_t n, emt_overflow mode, emt_wide_t *out)
{
    emt_fields_t f;
    int64_t y;
    int d, rc;
    if (!out)
        return EMT_EINVAL;
    rc = emt_fields_from_wide(t, &f);
    if (rc)
        return rc;
    rc = emt_plus_years(f.week_year, f.day, n, mode, &y, &d, NULL);
    if (rc)
        return rc;
    return emt_fields_to_wide(y, d, f.ns_of_day, out);
}

int emt_add_years(int64_t unix_ns, int64_t n, emt_overflow mode, int64_t *out)
{
    emt_wide_t r;
    int rc;
    if (!out)
        return EMT_EINVAL;
    rc = emt_wide_add_years(emt_wide_from_unix_ns(unix_ns), n, mode, &r);
    return rc ? rc : emt_wide_to_unix_ns(r, out);
}

int emt_add_ns(int64_t unix_ns, int64_t delta_ns, int64_t *out)
{
    return out ? checked_add(unix_ns, delta_ns, out) : EMT_EINVAL;
}

int emt_add_days(int64_t unix_ns, int64_t days, int64_t *out)
{
    int64_t d;
    if (!out)
        return EMT_EINVAL;
    if (checked_mul(days, NS_PER_DAY, &d))
        return EMT_ERANGE;
    return checked_add(unix_ns, d, out);
}

int emt_add_weeks(int64_t unix_ns, int64_t weeks, int64_t *out)
{
    int64_t d;
    if (!out)
        return EMT_EINVAL;
    if (checked_mul(weeks, 7 * NS_PER_DAY, &d))
        return EMT_ERANGE;
    return checked_add(unix_ns, d, out);
}

int emt_diff_ns(int64_t a, int64_t b, int64_t *out)
{
    if (!out)
        return EMT_EINVAL;
    if ((b < 0 && a > INT64_MAX + b) || (b > 0 && a < INT64_MIN + b))
        return EMT_ERANGE;
    *out = a - b;
    return EMT_OK;
}

int emt_wide_add_days(emt_wide_t t, int64_t days, emt_wide_t *out)
{
    emt_wide_t r;
    if (!out)
        return EMT_EINVAL;
    if (!emt_wide_valid(t))
        return EMT_ERANGE;
    r.ns_of_day = t.ns_of_day;
    if (checked_add(t.unix_day, days, &r.unix_day) || !emt_wide_valid(r))
        return EMT_ERANGE;
    *out = r;
    return EMT_OK;
}

int emt_wide_add_ns(emt_wide_t t, int64_t delta_ns, emt_wide_t *out)
{
    emt_wide_t d = emt_wide_from_unix_ns(delta_ns);
    emt_wide_t r;
    if (!out)
        return EMT_EINVAL;
    if (!emt_wide_valid(t))
        return EMT_ERANGE;
    r.unix_day = t.unix_day + d.unix_day; /* both small: cannot overflow */
    r.ns_of_day = t.ns_of_day + d.ns_of_day;
    if (r.ns_of_day >= NS_PER_DAY) {
        r.ns_of_day -= NS_PER_DAY;
        r.unix_day++;
    }
    if (!emt_wide_valid(r))
        return EMT_ERANGE;
    *out = r;
    return EMT_OK;
}

/* ---------- formatting ---------- */

/* The first `precision` decimal digits of ns_of_day / NS_PER_DAY, truncated.
 * Long division, so nothing ever exceeds 64 bits. */
static void frac_digits(int64_t ns_of_day, int precision, char *out)
{
    uint64_t rem = (uint64_t)ns_of_day;
    int i;
    for (i = 0; i < precision; i++) {
        rem *= 10; /* < 8.64e14 */
        out[i] = (char)('0' + (int)(rem / (uint64_t)NS_PER_DAY));
        rem %= (uint64_t)NS_PER_DAY;
    }
}

static void w_year(writer *w, int64_t week_year) { w_i64(w, week_year, 4); }

static int format_fields(char *buf, size_t size, emt_form form, const emt_fields_t *f, int precision)
{
    writer w;
    char d[EMT_MAX_FRACTION_DIGITS];
    int lo = 0;

    switch (form) {
    case EMT_FORM_TIME: lo = 3; break;
    case EMT_FORM_CLOCK: lo = 1; break;
    default: break;
    }
    if (precision < lo || precision > EMT_MAX_FRACTION_DIGITS)
        return w_fail(buf, size, EMT_EINVAL);

    w_init(&w, buf, size);
    frac_digits(f->ns_of_day, precision, d);

    switch (form) {
    case EMT_FORM_STAMP:
    case EMT_FORM_RESTRICTED:
    case EMT_FORM_URL:
        w_year(&w, f->week_year);
        w_str(&w, form == EMT_FORM_STAMP ? "@" : form == EMT_FORM_URL ? "%40" : "emt");
        w_u64(&w, (uint64_t)f->day, 3);
        if (precision) {
            w_char(&w, '.');
            w_mem(&w, d, (size_t)precision);
        }
        break;
    case EMT_FORM_SHORT:
        w_char(&w, '@');
        w_u64(&w, (uint64_t)f->day, 3);
        if (precision) {
            w_char(&w, '.');
            w_mem(&w, d, (size_t)precision);
        }
        break;
    case EMT_FORM_TIME:
        w_mem(&w, d, 3);
        if (precision > 3) {
            w_char(&w, '.');
            w_mem(&w, d + 3, (size_t)(precision - 3));
        }
        w_str(&w, "emt");
        break;
    case EMT_FORM_CLOCK:
        w_char(&w, '.');
        w_mem(&w, d, (size_t)precision);
        break;
    case EMT_FORM_MJD: {
        /* A real number truncated toward minus infinity, printed as sign and magnitude:
         * for a negative day count with a non-zero fraction F, |value| = (-day - 1) + (1 - F). */
        int64_t whole = f->mjd_day;
        int i, nonzero = 0;
        w_str(&w, "mjd");
        if (whole < 0) {
            for (i = 0; i < precision; i++)
                nonzero |= d[i] != '0';
            whole = -whole;
            if (nonzero) {
                int carry = 1; /* ten's complement of the digit string */
                whole -= 1;
                for (i = precision - 1; i >= 0; i--) {
                    int v = 9 - (d[i] - '0') + carry;
                    carry = v / 10;
                    d[i] = (char)('0' + v % 10);
                }
            }
            w_char(&w, '-');
        }
        w_u64(&w, (uint64_t)whole, 1);
        if (precision) {
            w_char(&w, '.');
            w_mem(&w, d, (size_t)precision);
        }
        break;
    }
    default:
        return w_fail(buf, size, EMT_EINVAL);
    }
    return w_finish(&w);
}

int emt_format_wide(char *buf, size_t size, emt_form form, emt_wide_t t, int precision)
{
    emt_fields_t f;
    int rc = emt_fields_from_wide(t, &f);
    if (rc)
        return w_fail(buf, size, rc);
    return format_fields(buf, size, form, &f, precision);
}

int emt_format(char *buf, size_t size, emt_form form, int64_t unix_ns, int precision)
{
    return emt_format_wide(buf, size, form, emt_wide_from_unix_ns(unix_ns), precision);
}

int emt_format_stamp(char *buf, size_t size, int64_t unix_ns, int precision)
{
    return emt_format(buf, size, EMT_FORM_STAMP, unix_ns, precision);
}

int emt_format_date(char *buf, size_t size, int64_t unix_ns)
{
    return emt_format(buf, size, EMT_FORM_STAMP, unix_ns, 0);
}

int emt_format_restricted(char *buf, size_t size, int64_t unix_ns, int precision)
{
    return emt_format(buf, size, EMT_FORM_RESTRICTED, unix_ns, precision);
}

int emt_format_url(char *buf, size_t size, int64_t unix_ns, int precision)
{
    return emt_format(buf, size, EMT_FORM_URL, unix_ns, precision);
}

int emt_format_short(char *buf, size_t size, int64_t unix_ns, int precision)
{
    return emt_format(buf, size, EMT_FORM_SHORT, unix_ns, precision);
}

int emt_format_time(char *buf, size_t size, int64_t unix_ns, int precision)
{
    return emt_format(buf, size, EMT_FORM_TIME, unix_ns, precision);
}

int emt_format_clock(char *buf, size_t size, int64_t unix_ns, int precision)
{
    return emt_format(buf, size, EMT_FORM_CLOCK, unix_ns, precision);
}

int emt_format_mjd(char *buf, size_t size, int64_t unix_ns, int precision)
{
    return emt_format(buf, size, EMT_FORM_MJD, unix_ns, precision);
}

int emt_format_time_of_day(char *buf, size_t size, int64_t ns_of_day, int precision)
{
    emt_fields_t f;
    if (ns_of_day < 0 || ns_of_day >= NS_PER_DAY)
        return w_fail(buf, size, EMT_EINVAL);
    memset(&f, 0, sizeof f);
    f.ns_of_day = ns_of_day;
    return format_fields(buf, size, EMT_FORM_TIME, &f, precision);
}

/* ---------- ISO 8601 (for interchange) ---------- */

static int w_iso8601(writer *w, emt_wide_t t, int subsec_digits)
{
    int64_t gy, sec, sub;
    int mo, md;
    if (subsec_digits < 0 || subsec_digits > 9)
        return EMT_EINVAL;
    civil_from_days(t.unix_day, &gy, &mo, &md);
    sec = t.ns_of_day / 1000000000;
    sub = t.ns_of_day % 1000000000;
    if (gy < 0 || gy > 9999) {
        w_char(w, gy < 0 ? '-' : '+');
        w_u64(w, (uint64_t)(gy < 0 ? -gy : gy), 4);
    } else {
        w_u64(w, (uint64_t)gy, 4);
    }
    w_char(w, '-');
    w_u64(w, (uint64_t)mo, 2);
    w_char(w, '-');
    w_u64(w, (uint64_t)md, 2);
    w_char(w, 'T');
    w_u64(w, (uint64_t)(sec / 3600), 2);
    w_char(w, ':');
    w_u64(w, (uint64_t)(sec / 60 % 60), 2);
    w_char(w, ':');
    w_u64(w, (uint64_t)(sec % 60), 2);
    if (subsec_digits) {
        w_char(w, '.');
        w_u64(w, (uint64_t)sub / POW10[9 - subsec_digits], subsec_digits);
    }
    w_char(w, 'Z');
    return EMT_OK;
}

int emt_format_iso8601_wide(char *buf, size_t size, emt_wide_t t, int subsec_digits)
{
    writer w;
    int rc;
    if (t.ns_of_day < 0 || t.ns_of_day >= NS_PER_DAY)
        return w_fail(buf, size, EMT_EINVAL);
    if (!emt_wide_valid(t))
        return w_fail(buf, size, EMT_ERANGE);
    w_init(&w, buf, size);
    rc = w_iso8601(&w, t, subsec_digits);
    return rc ? w_fail(buf, size, rc) : w_finish(&w);
}

int emt_format_iso8601(char *buf, size_t size, int64_t unix_ns, int subsec_digits)
{
    return emt_format_iso8601_wide(buf, size, emt_wide_from_unix_ns(unix_ns), subsec_digits);
}

/* ---------- templates ---------- */

static int words_fields(char *buf, size_t size, const emt_fields_t *f, emt_words_style style);

static const char *const WEEKDAY_NAMES[7] = {"Monday", "Tuesday", "Wednesday", "Thursday",
                                             "Friday", "Saturday", "Sunday"};

int emt_format_template_wide(char *buf, size_t size, const char *tmpl, emt_wide_t t)
{
    writer w;
    emt_fields_t f;
    const char *p;
    char tmp[EMT_BUFSIZE];
    char d[EMT_MAX_FRACTION_DIGITS];
    int rc;

    if (!tmpl)
        return w_fail(buf, size, EMT_EINVAL);
    rc = emt_fields_from_wide(t, &f);
    if (rc)
        return w_fail(buf, size, rc);
    w_init(&w, buf, size);

    for (p = tmpl; *p; p++) {
        int prec = -1;
        emt_form form = EMT_FORM_STAMP;
        int is_form = 0;
        if (*p != '%') {
            w_char(&w, *p);
            continue;
        }
        p++;
        if (is_digit(*p)) {
            prec = 0;
            while (is_digit(*p)) {
                prec = prec * 10 + (*p - '0');
                if (prec > 99)
                    return w_fail(buf, size, EMT_EINVAL);
                p++;
            }
        }
        if (prec >= 0 && !strchr("SRUJhTCFI", *p))
            return w_fail(buf, size, *p ? EMT_EINVAL : EMT_ESYNTAX);
        switch (*p) {
        case 'S': form = EMT_FORM_STAMP; is_form = 1; if (prec < 0) prec = 5; break;
        case 'R': form = EMT_FORM_RESTRICTED; is_form = 1; if (prec < 0) prec = 5; break;
        case 'U': form = EMT_FORM_URL; is_form = 1; if (prec < 0) prec = 5; break;
        case 'J': form = EMT_FORM_MJD; is_form = 1; if (prec < 0) prec = 5; break;
        case 'h': form = EMT_FORM_SHORT; is_form = 1; if (prec < 0) prec = 3; break;
        case 'T': form = EMT_FORM_TIME; is_form = 1; if (prec < 0) prec = 3; break;
        case 'C': form = EMT_FORM_CLOCK; is_form = 1; if (prec < 0) prec = 3; break;
        case 'E': form = EMT_FORM_STAMP; is_form = 1; prec = 0; break;
        case 'Y': w_year(&w, f.week_year); break;
        case 'D': w_u64(&w, (uint64_t)f.day, 3); break;
        case 'm':
            frac_digits(f.ns_of_day, 3, d);
            w_mem(&w, d, 3);
            break;
        case 'F':
            if (prec < 0)
                prec = 3;
            if (prec < 1 || prec > EMT_MAX_FRACTION_DIGITS)
                return w_fail(buf, size, EMT_EINVAL);
            frac_digits(f.ns_of_day, prec, d);
            w_mem(&w, d, (size_t)prec);
            break;
        case 'V': w_u64(&w, (uint64_t)f.iso_week, 1); break;
        case 'i': w_u64(&w, (uint64_t)f.iso_weekday, 1); break;
        case 'q': if (f.quarter_number) w_u64(&w, (uint64_t)f.quarter_number, 1); break;
        case 'k': if (f.week_of_quarter) w_u64(&w, (uint64_t)f.week_of_quarter, 1); break;
        case 'P':
            rc = words_fields(tmp, sizeof tmp, &f, EMT_WORDS_DISPLAY);
            if (rc < 0)
                return w_fail(buf, size, rc);
            w_mem(&w, tmp, (size_t)rc);
            break;
        case 'w': w_u64(&w, (uint64_t)f.weekday, 1); break;
        case 'W': w_u64(&w, (uint64_t)f.week, 2); break;
        case 'Q': w_u64(&w, (uint64_t)f.quarter, 1); break;
        case 'A': w_str(&w, WEEKDAY_NAMES[f.weekday]); break;
        case 'a': w_mem(&w, WEEKDAY_NAMES[f.weekday], 3); break;
        case 'L': w_char(&w, f.leap_week ? '1' : '0'); break;
        case 'G': w_str(&w, f.long_year ? "371" : "364"); break;
        case 'I':
            rc = w_iso8601(&w, t, prec < 0 ? 0 : prec);
            if (rc)
                return w_fail(buf, size, rc);
            break;
        case 'u':
            /* Unix seconds, floored: day * 86400 + seconds of day (fits easily). */
            w_i64(&w, t.unix_day * 86400 + t.ns_of_day / 1000000000, 1);
            break;
        case 'v':
            rc = emt_spoken(tmp, sizeof tmp, (int)(f.ns_of_day / EMT_NS_PER_MILLIDAY));
            if (rc < 0)
                return w_fail(buf, size, rc);
            w_mem(&w, tmp, (size_t)rc);
            break;
        case 'n': w_char(&w, '\n'); break;
        case 't': w_char(&w, '\t'); break;
        case '%': w_char(&w, '%'); break;
        default: /* includes a trailing lone '%' */
            return w_fail(buf, size, EMT_ESYNTAX);
        }
        if (is_form) {
            rc = format_fields(tmp, sizeof tmp, form, &f, prec);
            if (rc < 0)
                return w_fail(buf, size, rc);
            w_mem(&w, tmp, (size_t)rc);
        }
    }
    return w_finish(&w);
}

int emt_format_template(char *buf, size_t size, const char *tmpl, int64_t unix_ns)
{
    return emt_format_template_wide(buf, size, tmpl, emt_wide_from_unix_ns(unix_ns));
}

/* ---------- parsing ---------- */

/* A written fraction 0.DIGITS of a unit of 864 * 10^k ns (k = 11: a day) names the
 * interval [D, D + 1) * 864 * 10^k / 10^len nanoseconds.  This computes, exactly and
 * without any product exceeding 64 bits:
 *     *q    floor of the interval start
 *     *rem  what the floor dropped, and *p its denominator (start = q + rem / p, rem < p)
 * The interval is 864 / p nanoseconds wide.  With len <= k the start is a whole
 * nanosecond: rem = 0, p = 1. */
static void frac_scale(const char *digits, size_t len, int k, int64_t *q, int64_t *rem, int64_t *p)
{
    uint64_t v = 0, pp, hi, lo, t;
    size_t i;
    for (i = 0; i < len; i++)
        v = v * 10 + (uint64_t)(digits[i] - '0'); /* < 1e18 */
    if (len <= (size_t)k) {
        *q = (int64_t)(v * 864 * POW10[(size_t)k - len]); /* < 864e11 */
        *rem = 0;
        *p = 1;
        return;
    }
    pp = POW10[len - (size_t)k]; /* <= 1e13 */
    hi = v / pp;
    lo = v % pp;
    t = lo * 864; /* < 8.64e15 */
    *q = (int64_t)(hi * 864 + t / pp);
    *rem = (int64_t)(t % pp);
    *p = (int64_t)pp;
}

/* SPEC section 3: parsing returns the EARLIEST whole nanosecond inside the named
 * interval, and only if the interval holds none, the floor of its start.
 * (reference: _earliest.)  For a non-negative magnitude the earliest candidate is the
 * ceiling of the start, q + 1 when anything was dropped; it lies inside the interval
 * iff 1 - rem/p < 864/p, i.e. rem > p - 864. */
static int64_t earliest_magnitude(const char *digits, size_t len, int k)
{
    int64_t q, rem, p;
    frac_scale(digits, len, k, &q, &rem, &p);
    return (rem != 0 && rem > p - 864) ? q + 1 : q;
}

/* Optional ".digits{1,18}" at s[*i]; on success *i is past it. */
static int scan_fraction(const char *s, size_t len, size_t *i, const char **fs, size_t *fn)
{
    *fs = NULL;
    *fn = 0;
    if (*i < len && s[*i] == '.') {
        size_t start = ++*i;
        while (*i < len && is_digit(s[*i]))
            ++*i;
        *fs = s + start;
        *fn = *i - start;
        if (*fn < 1 || *fn > EMT_MAX_FRACTION_DIGITS)
            return EMT_ESYNTAX;
    }
    return EMT_OK;
}

static int all_zero(const char *s, size_t n)
{
    size_t i;
    for (i = 0; i < n; i++)
        if (s[i] != '0')
            return 0;
    return 1;
}

static int parse_stamp(const char *s, size_t len, int allow_url, emt_wide_t *out)
{
    size_t i = 0, ys, yn, fn, k;
    const char *fs;
    int neg = 0, day;
    int64_t wy = 0;

    if (i < len && s[i] == '-') {
        neg = 1;
        i++;
    }
    ys = i;
    while (i < len && is_digit(s[i]))
        i++;
    yn = i - ys;
    if (yn < 4)
        return EMT_ESYNTAX;
    if (i < len && s[i] == '@')
        i += 1;
    else if (len - i >= 3 && memcmp(s + i, "emt", 3) == 0)
        i += 3;
    else if (allow_url && len - i >= 3 && memcmp(s + i, "%40", 3) == 0)
        i += 3;
    else
        return EMT_ESYNTAX;
    if (len - i < 3 || !is_digit(s[i]) || !is_digit(s[i + 1]) || !is_digit(s[i + 2]))
        return EMT_ESYNTAX;
    day = (s[i] - '0') * 100 + (s[i + 1] - '0') * 10 + (s[i + 2] - '0');
    i += 3;
    if (scan_fraction(s, len, &i, &fs, &fn) || i != len)
        return EMT_ESYNTAX;
    if (yn > 4 && s[ys] == '0')
        return EMT_ESYNTAX; /* non-canonical year */
    if (neg && all_zero(s + ys, yn))
        return EMT_ESYNTAX; /* -0000 */
    if (yn > 9)
        return EMT_ERANGE; /* well-formed, beyond EMT_WEEK_YEAR_MAX */
    for (k = 0; k < yn; k++)
        wy = wy * 10 + (s[ys + k] - '0');
    return emt_fields_to_wide(neg ? -wy : wy, day, fn ? earliest_magnitude(fs, fn, 11) : 0, out);
}

static int parse_mjd(const char *s, size_t len, emt_wide_t *out)
{
    size_t i, ns, nn, fn, k;
    const char *fs;
    int neg = 0;
    int64_t n = 0, q = 0, rem = 0, p = 1;
    emt_wide_t t;

    if (len < 3)
        return EMT_ESYNTAX;
    if (memcmp(s, "mjd", 3) == 0) {
        i = 3;
    } else if (memcmp(s, "MJD", 3) == 0) {
        i = 3;
        if (i < len && s[i] == ' ')
            i++;
    } else {
        return EMT_ESYNTAX;
    }
    if (i < len && s[i] == '-') {
        neg = 1;
        i++;
    }
    ns = i;
    while (i < len && is_digit(s[i]))
        i++;
    nn = i - ns;
    if (nn < 1)
        return EMT_ESYNTAX;
    if (scan_fraction(s, len, &i, &fs, &fn) || i != len)
        return EMT_ESYNTAX;
    if (nn > 1 && s[ns] == '0')
        return EMT_ESYNTAX; /* non-canonical day count */
    if (neg && all_zero(s + ns, nn) && all_zero(fs, fn))
        return EMT_ESYNTAX; /* negative zero */
    if (nn > 12)
        return EMT_ERANGE;
    for (k = 0; k < nn; k++)
        n = n * 10 + (s[ns + k] - '0');
    if (fn)
        frac_scale(fs, fn, 11, &q, &rem, &p);
    if (!neg) {
        t.unix_day = n;
        t.ns_of_day = (rem != 0 && rem > p - 864) ? q + 1 : q;
    } else {
        /* The value is -(n + x) with x = (q + rem/p) ns: the interval runs from there
         * 864/p ns toward zero.  Its earliest whole nanosecond is -(n days + q ns), the
         * ceiling of the start, which is inside iff rem/p < 864/p; otherwise there is none
         * and the result is the floor of the start, -(n days + q + 1 ns). */
        if (rem >= 864)
            q += 1;
        if (q == 0) {
            t.unix_day = -n;
            t.ns_of_day = 0;
        } else {
            t.unix_day = -n - 1;
            t.ns_of_day = NS_PER_DAY - q;
        }
    }
    t.unix_day -= EMT_MJD_UNIX_EPOCH;
    if (!emt_wide_valid(t))
        return EMT_ERANGE;
    {
        /* Stay inside the range the formatters accept. */
        emt_fields_t f;
        int rc = emt_fields_from_wide(t, &f);
        if (rc)
            return rc;
    }
    *out = t;
    return EMT_OK;
}

static int parse_any(const char *s, size_t len, int allow_url, emt_wide_t *out)
{
    if (!s || !out)
        return EMT_EINVAL;
    if (len && (s[0] == 'm' || s[0] == 'M'))
        return parse_mjd(s, len, out);
    return parse_stamp(s, len, allow_url, out);
}

int emt_parse_wide_n(const char *s, size_t len, emt_wide_t *out)
{
    return parse_any(s, len, 0, out);
}

int emt_parse_wide(const char *s, emt_wide_t *out)
{
    return s ? parse_any(s, strlen(s), 0, out) : EMT_EINVAL;
}

int emt_parse_url_wide(const char *s, emt_wide_t *out)
{
    return s ? emt_parse_url_wide_n(s, strlen(s), out) : EMT_EINVAL;
}

int emt_parse_url_wide_n(const char *s, size_t len, emt_wide_t *out)
{
    return parse_any(s, len, 1, out);
}

static int parse_ns(const char *s, size_t len, int allow_url, int64_t *unix_ns)
{
    emt_wide_t t;
    int rc;
    if (!unix_ns)
        return EMT_EINVAL;
    rc = parse_any(s, len, allow_url, &t);
    return rc ? rc : emt_wide_to_unix_ns(t, unix_ns);
}

int emt_parse_n(const char *s, size_t len, int64_t *unix_ns) { return parse_ns(s, len, 0, unix_ns); }

int emt_parse(const char *s, int64_t *unix_ns)
{
    return s ? parse_ns(s, strlen(s), 0, unix_ns) : EMT_EINVAL;
}

int emt_parse_url_n(const char *s, size_t len, int64_t *unix_ns)
{
    return parse_ns(s, len, 1, unix_ns);
}

int emt_parse_url(const char *s, int64_t *unix_ns)
{
    return s ? parse_ns(s, strlen(s), 1, unix_ns) : EMT_EINVAL;
}

int emt_parse_time_n(const char *s, size_t len, int64_t *ns_of_day)
{
    char digits[EMT_MAX_FRACTION_DIGITS];
    size_t i, n = 3;

    if (!s || !ns_of_day)
        return EMT_EINVAL;
    if (len < 3 || !is_digit(s[0]) || !is_digit(s[1]) || !is_digit(s[2]))
        return EMT_ESYNTAX;
    memcpy(digits, s, 3);
    i = 3;
    if (i < len && s[i] == '.') {
        i++;
        while (i < len && is_digit(s[i])) {
            if (n == EMT_MAX_FRACTION_DIGITS)
                return EMT_ESYNTAX; /* more than 15 decimals of a milliday */
            digits[n++] = s[i++];
        }
        if (n == 3)
            return EMT_ESYNTAX;
    }
    if (len - i == 3 && memcmp(s + i, "emt", 3) == 0)
        i += 3;
    else if (len - i == 4 && memcmp(s + i, " EMT", 4) == 0)
        i += 4;
    else
        return EMT_ESYNTAX;
    *ns_of_day = earliest_magnitude(digits, n, 11);
    return EMT_OK;
}

int emt_parse_time(const char *s, int64_t *ns_of_day)
{
    return s ? emt_parse_time_n(s, strlen(s), ns_of_day) : EMT_EINVAL;
}

/* ---------- durations ---------- */

int emt_format_duration(char *buf, size_t size, int64_t ns, emt_unit unit, int precision)
{
    writer w;
    char d[6 + EMT_MAX_FRACTION_DIGITS];
    uint64_t mag = ns < 0 ? (uint64_t)0 - (uint64_t)ns : (uint64_t)ns;
    uint64_t whole = mag / (uint64_t)NS_PER_DAY; /* <= 106 751 */
    uint64_t rem = mag % (uint64_t)NS_PER_DAY;
    int shift, i, nonzero;
    const char *suffix;

    switch (unit) {
    case EMT_UNIT_DAY: shift = 0; suffix = "d"; break;
    case EMT_UNIT_DECIDAY: shift = 1; suffix = "dd"; break;
    case EMT_UNIT_CENTIDAY: shift = 2; suffix = "cd"; break;
    case EMT_UNIT_MILLIDAY: shift = 3; suffix = "md"; break;
    case EMT_UNIT_MICRODAY: shift = 6; suffix = "ud"; break;
    default: return w_fail(buf, size, EMT_EINVAL);
    }
    if (precision < 0 || precision > EMT_MAX_FRACTION_DIGITS)
        return w_fail(buf, size, EMT_EINVAL);

    /* Decimal expansion of |ns| in days; the unit only moves the decimal point. */
    frac_digits((int64_t)rem, shift + precision, d);
    for (i = 0; i < shift; i++)
        whole = whole * 10 + (uint64_t)(d[i] - '0');
    nonzero = whole != 0;
    for (i = shift; i < shift + precision; i++)
        nonzero |= d[i] != '0';

    w_init(&w, buf, size);
    if (ns < 0 && nonzero)
        w_char(&w, '-');
    w_u64(&w, whole, 1);
    if (precision) {
        w_char(&w, '.');
        w_mem(&w, d + shift, (size_t)precision);
    }
    w_str(&w, suffix);
    return w_finish(&w);
}

/* The number part of a duration, s[0..len), in a unit of 864 * 10^exp10 ns. */
static int parse_duration_number(const char *s, size_t len, int exp10, int64_t *ns)
{
    size_t i = 0, ws, wn, fn, k;
    const char *fs;
    int neg = 0;
    int64_t whole = 0, per, frac;
    uint64_t limit, mag;

    if (i < len && s[i] == '-') {
        neg = 1;
        i++;
    }
    ws = i;
    while (i < len && is_digit(s[i]))
        i++;
    wn = i - ws;
    if (wn < 1)
        return EMT_ESYNTAX;
    if (scan_fraction(s, len, &i, &fs, &fn) || i != len)
        return EMT_ESYNTAX;
    if (wn > 1 && s[ws] == '0')
        return EMT_ESYNTAX;
    if (wn > 18)
        return EMT_ERANGE;
    for (k = 0; k < wn; k++)
        whole = whole * 10 + (s[ws + k] - '0');
    per = 864 * (int64_t)POW10[exp10]; /* nanoseconds per unit */
    /* Build the magnitude unsigned: a negative duration may reach 2^63 ns (INT64_MIN). */
    limit = neg ? (uint64_t)INT64_MAX + 1u : (uint64_t)INT64_MAX;
    if ((uint64_t)whole > limit / (uint64_t)per)
        return EMT_ERANGE;
    mag = (uint64_t)whole * (uint64_t)per;
    frac = fn ? earliest_magnitude(fs, fn, exp10) : 0; /* the same rule, on the magnitude */
    if ((uint64_t)frac > limit - mag)
        return EMT_ERANGE;
    mag += (uint64_t)frac;
    if (!neg)
        *ns = (int64_t)mag;
    else if (mag > (uint64_t)INT64_MAX)
        *ns = INT64_MIN;
    else
        *ns = -(int64_t)mag;
    return EMT_OK;
}

/* Unit symbols, longest first; exp10 such that the unit is 864 * 10^exp10 ns. */
static const struct {
    const char *sym;
    size_t n;
    int exp10;
} DUR_SUFFIX[] = {{"\xc2\xb5" "d", 3, 5}, {"dd", 2, 10}, {"cd", 2, 9}, {"md", 2, 8}, {"ud", 2, 5}, {"d", 1, 11}};

int emt_parse_duration_n(const char *s, size_t len, int64_t *ns)
{
    size_t k, nlen;
    if (!s || !ns)
        return EMT_EINVAL;
    /* the number part is digits, '-' and '.' only, so the suffix is everything after it */
    for (nlen = 0; nlen < len && (is_digit(s[nlen]) || s[nlen] == '-' || s[nlen] == '.'); nlen++)
        ;
    for (k = 0; k < sizeof DUR_SUFFIX / sizeof DUR_SUFFIX[0]; k++)
        if (len - nlen == DUR_SUFFIX[k].n && memcmp(s + nlen, DUR_SUFFIX[k].sym, DUR_SUFFIX[k].n) == 0)
            return parse_duration_number(s, nlen, DUR_SUFFIX[k].exp10, ns);
    return EMT_ESYNTAX;
}

int emt_parse_duration(const char *s, int64_t *ns)
{
    return s ? emt_parse_duration_n(s, strlen(s), ns) : EMT_EINVAL;
}

/* ---------- spoken English ---------- */

int emt_spoken(char *buf, size_t size, int millidays)
{
    static const char *const ONES[20] = {"zero", "one", "two", "three", "four", "five", "six",
                                         "seven", "eight", "nine", "ten", "eleven", "twelve",
                                         "thirteen", "fourteen", "fifteen", "sixteen", "seventeen",
                                         "eighteen", "nineteen"};
    static const char *const TENS[10] = {"", "", "twenty", "thirty", "forty", "fifty",
                                         "sixty", "seventy", "eighty", "ninety"};
    writer w;
    int h, r;
    if (millidays < 0 || millidays > 999)
        return w_fail(buf, size, EMT_EINVAL);
    h = millidays / 100;
    r = millidays % 100;
    w_init(&w, buf, size);
    w_str(&w, ONES[h]);
    w_char(&w, ' ');
    if (r == 0) {
        w_str(&w, "hundred");
    } else if (r < 10) {
        w_str(&w, "oh ");
        w_str(&w, ONES[r]);
    } else if (r < 20) {
        w_str(&w, ONES[r]);
    } else {
        w_str(&w, TENS[r / 10]);
        if (r % 10) {
            w_char(&w, '-');
            w_str(&w, ONES[r % 10]);
        }
    }
    w_str(&w, " E M T");
    return w_finish(&w);
}

int emt_format_spoken(char *buf, size_t size, int64_t unix_ns)
{
    emt_wide_t t = emt_wide_from_unix_ns(unix_ns);
    /* the milliday, truncated: ns_of_day * 1000 / 86400e9 */
    return emt_spoken(buf, size, (int)(t.ns_of_day / EMT_NS_PER_MILLIDAY));
}

/* ---------- weeks, quarters and dates in words (SPEC section 3a) ---------- */

static const char *const SEASON_NAMES[4] = {"Winter", "Spring", "Summer", "Fall"};

const char *emt_weekday_name(int iso_weekday)
{
    return iso_weekday >= 1 && iso_weekday <= 7 ? WEEKDAY_NAMES[iso_weekday - 1] : NULL;
}

static const char *ordinal_suffix(int n)
{
    int t = n % 100;
    if (t >= 10 && t <= 20)
        return "th";
    switch (n % 10) {
    case 1: return "st";
    case 2: return "nd";
    case 3: return "rd";
    default: return "th";
    }
}

static void w_ordinal(writer *w, int n)
{
    w_u64(w, (uint64_t)n, 1);
    w_str(w, ordinal_suffix(n));
}

int emt_ordinal(char *buf, size_t size, int n)
{
    writer w;
    if (n < 0)
        return w_fail(buf, size, EMT_EINVAL);
    w_init(&w, buf, size);
    w_ordinal(&w, n);
    return w_finish(&w);
}

int emt_labels(int64_t week_year, int day, emt_labels_t *out)
{
    if (!out)
        return EMT_EINVAL;
    if (!week_year_ok(week_year))
        return EMT_ERANGE;
    if (day < 0 || day >= year_length(week_year))
        return EMT_ENODAY;
    out->leap_week = day >= 364;
    out->iso_week = day / 7 + 1;
    out->iso_weekday = day % 7 + 1;
    out->quarter_number = out->leap_week ? 0 : day / 91 + 1;
    out->week_of_quarter = out->leap_week ? 0 : (day % 91) / 7 + 1;
    out->moon = out->leap_week ? 0 : day / 28 + 1;
    out->day_of_moon = out->leap_week ? 0 : day % 28 + 1;
    out->weekday_name = WEEKDAY_NAMES[day % 7];
    return EMT_OK;
}

static int words_fields(char *buf, size_t size, const emt_fields_t *f, emt_words_style style)
{
    writer w;
    const char *wd = WEEKDAY_NAMES[f->day % 7];
    w_init(&w, buf, size);
    switch (style) {
    case EMT_WORDS_DAY:
        w_year(&w, f->week_year);
        w_str(&w, " day ");
        w_u64(&w, (uint64_t)f->day, 3);
        break;
    case EMT_WORDS_DISPLAY:
        w_str(&w, wd);
        if (f->leap_week) {
            w_str(&w, " \xc2\xb7 leap week");
        } else {
            w_str(&w, " \xc2\xb7 week ");
            w_u64(&w, (uint64_t)f->iso_week, 1);
            w_str(&w, " \xc2\xb7 Q");
            w_u64(&w, (uint64_t)f->quarter_number, 1);
        }
        break;
    case EMT_WORDS_MOON:
        if (!f->leap_week) {
            w_str(&w, "moon ");
            w_u64(&w, (uint64_t)f->moon, 1);
            w_str(&w, ", day ");
            w_u64(&w, (uint64_t)f->day_of_moon, 1);
            w_str(&w, ", ");
            w_year(&w, f->week_year);
            break;
        }
        /* fall through */
    case EMT_WORDS_QUARTER:
    case EMT_WORDS_SEASON:
        if (f->leap_week) {
            w_str(&w, "leap ");
            w_str(&w, wd);
            w_char(&w, ' ');
        } else {
            w_str(&w, "the ");
            w_ordinal(&w, f->week_of_quarter);
            w_char(&w, ' ');
            w_str(&w, wd);
            if (style == EMT_WORDS_QUARTER) {
                w_str(&w, " of Q");
                w_u64(&w, (uint64_t)f->quarter_number, 1);
            } else {
                w_str(&w, " of ");
                w_str(&w, SEASON_NAMES[f->quarter_number - 1]);
            }
            w_char(&w, ' ');
        }
        w_year(&w, f->week_year);
        break;
    case EMT_WORDS_YEAR:
        w_str(&w, "the ");
        w_ordinal(&w, f->iso_week);
        w_char(&w, ' ');
        w_str(&w, wd);
        w_str(&w, " of ");
        w_year(&w, f->week_year);
        break;
    case EMT_WORDS_WEEK:
        w_str(&w, wd);
        w_str(&w, " of week ");
        w_u64(&w, (uint64_t)f->iso_week, 1);
        w_str(&w, ", ");
        w_year(&w, f->week_year);
        break;
    default:
        return w_fail(buf, size, EMT_EINVAL);
    }
    return w_finish(&w);
}

int emt_words(char *buf, size_t size, int64_t week_year, int day, emt_words_style style)
{
    emt_wide_t t;
    emt_fields_t f;
    int rc = emt_fields_to_wide(week_year, day, 0, &t);
    if (rc)
        return w_fail(buf, size, rc);
    rc = emt_fields_from_wide(t, &f);
    if (rc)
        return w_fail(buf, size, rc);
    return words_fields(buf, size, &f, style);
}

int emt_format_words_wide(char *buf, size_t size, emt_wide_t t, emt_words_style style)
{
    emt_fields_t f;
    int rc = emt_fields_from_wide(t, &f);
    if (rc)
        return w_fail(buf, size, rc);
    return words_fields(buf, size, &f, style);
}

int emt_format_words(char *buf, size_t size, int64_t unix_ns, emt_words_style style)
{
    return emt_format_words_wide(buf, size, emt_wide_from_unix_ns(unix_ns), style);
}

/* --- strict reading: a tiny cursor over (s, len) --- */

typedef struct {
    const char *s;
    size_t len, i;
} cursor;

static int c_lit(cursor *c, const char *lit)
{
    size_t n = strlen(lit);
    if (c->len - c->i < n || memcmp(c->s + c->i, lit, n) != 0)
        return 0;
    c->i += n;
    return 1;
}

/* One of the names; returns its index or -1.  No name is a prefix of another. */
static int c_name(cursor *c, const char *const *names, int count)
{
    int k;
    for (k = 0; k < count; k++)
        if (c_lit(c, names[k]))
            return k;
    return -1;
}

/* [1-9][0-9]? */
static int c_small(cursor *c, int *n)
{
    if (c->i >= c->len || c->s[c->i] < '1' || c->s[c->i] > '9')
        return 0;
    *n = c->s[c->i++] - '0';
    if (c->i < c->len && is_digit(c->s[c->i]))
        *n = *n * 10 + (c->s[c->i++] - '0');
    return 1;
}

/* [1-9][0-9]?(st|nd|rd|th), and the suffix must be the right one for the number. */
static int c_ordinal(cursor *c, int *n)
{
    if (!c_small(c, n) || c->len - c->i < 2)
        return 0;
    if (memcmp(c->s + c->i, ordinal_suffix(*n), 2) != 0)
        return 0;
    c->i += 2;
    return 1;
}

/* -?[0-9]{4,} to the end of the string, canonical (no -0000, no leading zero beyond four
 * digits).  EMT_OK, EMT_ESYNTAX or EMT_ERANGE. */
static int c_year_to_end(cursor *c, int64_t *week_year)
{
    size_t k, nd;
    int neg = 0;
    int64_t v = 0;
    if (c->i < c->len && c->s[c->i] == '-') {
        neg = 1;
        c->i++;
    }
    nd = c->len - c->i;
    if (nd < 4)
        return EMT_ESYNTAX;
    for (k = c->i; k < c->len; k++)
        if (!is_digit(c->s[k]))
            return EMT_ESYNTAX;
    if (nd > 4 && c->s[c->i] == '0')
        return EMT_ESYNTAX;
    if (neg && all_zero(c->s + c->i, nd))
        return EMT_ESYNTAX;
    if (nd > 9)
        return EMT_ERANGE;
    for (k = c->i; k < c->len; k++)
        v = v * 10 + (c->s[k] - '0');
    *week_year = neg ? -v : v;
    c->i = c->len;
    return EMT_OK;
}

int emt_parse_words_n(const char *s, size_t len, int64_t *week_year, int *day)
{
    static const char *const SEASONS_IN[5] = {"Winter", "Spring", "Summer", "Fall", "Autumn"};
    cursor c;
    int64_t y = 0;
    int d = -1, rc, wd, n, q;

    if (!s || !week_year || !day)
        return EMT_EINVAL;
    c.s = s;
    c.len = len;
    c.i = 0;
    if (c_lit(&c, "the ")) {
        /* the ORD WEEKDAY of (Q[1-4] |SEASON )?YEAR */
        if (!c_ordinal(&c, &n) || !c_lit(&c, " ") || (wd = c_name(&c, WEEKDAY_NAMES, 7)) < 0 || !c_lit(&c, " of "))
            return EMT_ESYNTAX;
        q = -1;
        if (c_lit(&c, "Q")) {
            if (c.i >= c.len || c.s[c.i] < '1' || c.s[c.i] > '4')
                return EMT_ESYNTAX;
            q = c.s[c.i++] - '1';
            if (!c_lit(&c, " "))
                return EMT_ESYNTAX;
        } else if ((q = c_name(&c, SEASONS_IN, 5)) >= 0) {
            if (q == 4)
                q = 3;
            if (!c_lit(&c, " "))
                return EMT_ESYNTAX;
        }
        if ((rc = c_year_to_end(&c, &y)) != EMT_OK)
            return rc;
        if (q < 0) {
            d = (n - 1) * 7 + wd;
        } else {
            if (n > 13)
                return EMT_ESYNTAX; /* a quarter has 13 weeks */
            d = q * 91 + (n - 1) * 7 + wd;
        }
    } else if (c_lit(&c, "moon ")) {
        /* moon N, day M, YEAR */
        int mo, dm;
        if (!c_small(&c, &mo) || !c_lit(&c, ", day ") || !c_small(&c, &dm) || !c_lit(&c, ", "))
            return EMT_ESYNTAX;
        if (mo > 13 || dm > 28)
            return EMT_ESYNTAX; /* 13 moons of 28 days */
        if ((rc = c_year_to_end(&c, &y)) != EMT_OK)
            return rc;
        d = (mo - 1) * 28 + dm - 1;
    } else if (c_lit(&c, "leap ")) {
        /* leap WEEKDAY YEAR */
        if ((wd = c_name(&c, WEEKDAY_NAMES, 7)) < 0 || !c_lit(&c, " "))
            return EMT_ESYNTAX;
        if ((rc = c_year_to_end(&c, &y)) != EMT_OK)
            return rc;
        d = 364 + wd;
    } else if ((wd = c_name(&c, WEEKDAY_NAMES, 7)) >= 0) {
        /* WEEKDAY of week N, YEAR */
        if (!c_lit(&c, " of week ") || !c_small(&c, &n) || !c_lit(&c, ", "))
            return EMT_ESYNTAX;
        if ((rc = c_year_to_end(&c, &y)) != EMT_OK)
            return rc;
        d = (n - 1) * 7 + wd;
    } else {
        /* YEAR day DDD: the year ends at the first space */
        size_t sp = 0;
        cursor yc;
        while (sp < len && s[sp] != ' ')
            sp++;
        c.i = sp;
        if (!c_lit(&c, " day ") || c.len - c.i != 3 || !is_digit(s[c.i]) || !is_digit(s[c.i + 1]) ||
            !is_digit(s[c.i + 2]))
            return EMT_ESYNTAX;
        d = (s[c.i] - '0') * 100 + (s[c.i + 1] - '0') * 10 + (s[c.i + 2] - '0');
        yc.s = s;
        yc.len = sp;
        yc.i = 0;
        if ((rc = c_year_to_end(&yc, &y)) != EMT_OK)
            return rc;
    }
    if (d < 0 || d >= year_length(y))
        return EMT_ENODAY;
    *week_year = y;
    *day = d;
    return EMT_OK;
}

int emt_parse_words(const char *s, int64_t *week_year, int *day)
{
    return s ? emt_parse_words_n(s, strlen(s), week_year, day) : EMT_EINVAL;
}

/* ---------- recurrences ---------- */

int emt_nth_weekday_of_quarter(int64_t week_year, int quarter_number, int n, int iso_weekday, int *day)
{
    if (!day)
        return EMT_EINVAL;
    if (!week_year_ok(week_year))
        return EMT_ERANGE;
    if (quarter_number < 1 || quarter_number > 4 || iso_weekday < 1 || iso_weekday > 7 || n == 0 || n < -13 ||
        n > 13)
        return EMT_EINVAL;
    *day = (quarter_number - 1) * 91 + (n > 0 ? n - 1 : 13 + n) * 7 + iso_weekday - 1;
    return EMT_OK;
}

int emt_nth_weekday_of_year(int64_t week_year, int n, int iso_weekday, int *day)
{
    int weeks;
    if (!day)
        return EMT_EINVAL;
    if (!week_year_ok(week_year))
        return EMT_ERANGE;
    weeks = year_length(week_year) / 7;
    if (iso_weekday < 1 || iso_weekday > 7 || n == 0 || n < -weeks || n > weeks)
        return EMT_EINVAL;
    *day = (n > 0 ? n - 1 : weeks + n) * 7 + iso_weekday - 1;
    return EMT_OK;
}

int emt_next_quarterly_wide(emt_wide_t after, int n, int iso_weekday, emt_wide_t *out)
{
    emt_fields_t f;
    int64_t yy;
    int q, d, rc;
    if (!out)
        return EMT_EINVAL;
    if (iso_weekday < 1 || iso_weekday > 7 || n == 0 || n < -13 || n > 13)
        return EMT_EINVAL;
    rc = emt_fields_from_wide(after, &f);
    if (rc)
        return rc;
    for (yy = f.week_year; yy <= f.week_year + 1; yy++) {
        for (q = 1; q <= 4; q++) {
            emt_wide_t t;
            rc = emt_nth_weekday_of_quarter(yy, q, n, iso_weekday, &d);
            if (rc == EMT_OK)
                rc = emt_fields_to_wide(yy, d, 0, &t);
            if (rc)
                return rc;
            if (emt_wide_cmp(t, after) > 0) {
                *out = t;
                return EMT_OK;
            }
        }
    }
    return EMT_ERANGE; /* unreachable: every quarter has every nth weekday */
}

int emt_next_quarterly(int64_t after_unix_ns, int n, int iso_weekday, int64_t *out)
{
    emt_wide_t t;
    int rc;
    if (!out)
        return EMT_EINVAL;
    rc = emt_next_quarterly_wide(emt_wide_from_unix_ns(after_unix_ns), n, iso_weekday, &t);
    return rc ? rc : emt_wide_to_unix_ns(t, out);
}

/* ---------- durations in words (SPEC section 3b) ---------- */

static const struct {
    emt_unit unit;
    const char *sym;
    int64_t size;
    int exp10;
    const char *formal1, *formal2, *short1, *short2;
} DUR_NAMES[5] = {
    {EMT_UNIT_DAY, "d", EMT_DAY, 11, "day", "days", "day", "days"},
    {EMT_UNIT_DECIDAY, "dd", EMT_DECIDAY, 10, "deciday", "decidays", "deci", "deci"},
    {EMT_UNIT_CENTIDAY, "cd", EMT_CENTIDAY, 9, "centiday", "centidays", "centi", "centi"},
    {EMT_UNIT_MILLIDAY, "md", EMT_MILLIDAY, 8, "milliday", "millidays", "milli", "milli"},
    {EMT_UNIT_MICRODAY, "ud", EMT_MICRODAY, 5, "microday", "microdays", "micro", "micro"}};

int emt_duration_words(char *buf, size_t size, int64_t ns, emt_unit unit, emt_duration_style style, int precision)
{
    char num[EMT_BUFSIZE];
    writer w;
    int k, n, one;
    if (style != EMT_DURATION_SHORT && style != EMT_DURATION_FORMAL)
        return w_fail(buf, size, EMT_EINVAL);
    if (unit == EMT_UNIT_AUTO) {
        /* |ns| >= size, without negating INT64_MIN */
        for (k = 0; k < 4; k++)
            if (ns >= DUR_NAMES[k].size || ns <= -DUR_NAMES[k].size)
                break;
    } else {
        for (k = 0; k < 5 && DUR_NAMES[k].unit != unit; k++)
            ;
        if (k == 5)
            return w_fail(buf, size, EMT_EINVAL);
    }
    n = emt_format_duration(num, sizeof num, ns, DUR_NAMES[k].unit, precision);
    if (n < 0)
        return w_fail(buf, size, n);
    n -= (int)strlen(DUR_NAMES[k].sym);
    one = (n == 1 && num[0] == '1') || (n == 2 && num[0] == '-' && num[1] == '1');
    w_init(&w, buf, size);
    w_mem(&w, num, (size_t)n);
    w_char(&w, ' ');
    if (style == EMT_DURATION_FORMAL)
        w_str(&w, one ? DUR_NAMES[k].formal1 : DUR_NAMES[k].formal2);
    else
        w_str(&w, one ? DUR_NAMES[k].short1 : DUR_NAMES[k].short2);
    return w_finish(&w);
}

int emt_parse_duration_words_n(const char *s, size_t len, int64_t *ns)
{
    size_t sp, wl, i;
    int k, one;
    const char *word;
    if (!s || !ns)
        return EMT_EINVAL;
    /* NUMBER SPACE [a-z]+ : the number has no space, so the first space splits */
    for (sp = 0; sp < len && s[sp] != ' '; sp++)
        ;
    if (sp == len)
        return EMT_ESYNTAX;
    word = s + sp + 1;
    wl = len - sp - 1;
    if (wl == 0)
        return EMT_ESYNTAX;
    for (i = 0; i < wl; i++)
        if (word[i] < 'a' || word[i] > 'z')
            return EMT_ESYNTAX;
    one = (sp == 1 && s[0] == '1') || (sp == 2 && s[0] == '-' && s[1] == '1');
    for (k = 0; k < 5; k++) {
        const char *const forms[4] = {DUR_NAMES[k].formal1, DUR_NAMES[k].formal2, DUR_NAMES[k].short1,
                                      DUR_NAMES[k].short2};
        int f;
        for (f = 0; f < 4; f++) {
            if (strlen(forms[f]) != wl || memcmp(forms[f], word, wl) != 0)
                continue;
            /* a short name with one form (deci, centi...) goes with any number */
            if (strcmp(DUR_NAMES[k].short1, DUR_NAMES[k].short2) != 0 || f < 2) {
                int singular = (f == 0 || f == 2);
                if (singular != one)
                    return EMT_ESYNTAX;
            }
            return parse_duration_number(s, sp, DUR_NAMES[k].exp10, ns);
        }
    }
    return EMT_ESYNTAX;
}

int emt_parse_duration_words(const char *s, int64_t *ns)
{
    return s ? emt_parse_duration_words_n(s, strlen(s), ns) : EMT_EINVAL;
}
