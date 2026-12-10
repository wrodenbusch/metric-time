/*
 * libemt - Earth Metric Time for C.
 *
 * Portable C99, no dependencies, no allocation, no floating point.
 * A port of reference/emt_ref.py; it must agree with it on vectors/vectors.json.
 *
 * INSTANTS
 *   The everyday instant type is int64_t nanoseconds since 1970-01-01T00:00:00Z
 *   (POSIX time; every day is exactly 86 400 s).  That covers
 *       1677@260.00883  (INT64_MIN)   to   2262@102.99116  (INT64_MAX)
 *   i.e. 1677-09-21 to 2262-04-11.  Every int64_t value is a valid instant.
 *
 *   Outside that range use emt_wide_t, a (unix_day, ns_of_day) pair, which covers
 *   week-years -999 999 999 .. 999 999 999 with the same nanosecond resolution.
 *   Functions that take or return int64_t nanoseconds report EMT_ERANGE when a
 *   result does not fit (they never wrap and never saturate); the *_wide
 *   functions report EMT_ERANGE outside the wide range.
 *
 * NAMING
 *   The year number is the ISO week-numbering year and is NOT the Gregorian year
 *   on a few days around most New Years (1 January 2027 is 2026@368).  It is
 *   therefore always called week_year here.  Days, weeks, weekdays and quarters
 *   count from 0.
 *
 * RETURN VALUES
 *   Formatters return the number of characters written (excluding the NUL), like
 *   snprintf, or a negative emt_err.  On error the buffer holds "" (if size > 0).
 *   Everything else returns EMT_OK (0) or a negative emt_err.
 */
#ifndef EMT_H
#define EMT_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define EMT_VERSION_STRING "0.1.0"
#define EMT_SPEC_VERSION "1.0-draft5"

#define EMT_NS_PER_DAY INT64_C(86400000000000)
#define EMT_MJD_UNIX_EPOCH 40587 /* MJD of 1970-01-01 */
#define EMT_MAX_FRACTION_DIGITS 18
#define EMT_WEEK_YEAR_MIN INT64_C(-999999999)
#define EMT_WEEK_YEAR_MAX INT64_C(999999999)

/* A buffer of this size holds any single written form at any precision. */
#define EMT_BUFSIZE 48

typedef enum emt_err {
    EMT_OK = 0,
    EMT_EINVAL = -1,  /* bad argument (precision, NULL pointer, field out of range) */
    EMT_ERANGE = -2,  /* instant or result outside the representable range */
    EMT_ESYNTAX = -3, /* string is not a valid Earth Metric Time form */
    EMT_ENODAY = -4,  /* well-formed, but that day does not exist in that week-year */
    EMT_ENOSPC = -5   /* output buffer too small */
} emt_err;

const char *emt_strerror(int err);

/* Extended-range instant.  0 <= ns_of_day < EMT_NS_PER_DAY. */
typedef struct emt_wide_t {
    int64_t unix_day;  /* floor(unix_ns / 86400e9): days since 1970-01-01 */
    int64_t ns_of_day; /* nanoseconds since 00:00 UTC */
} emt_wide_t;

/* Every field of an instant (SPEC section 5.1). */
typedef struct emt_fields_t {
    int64_t week_year; /* ISO week-numbering year.  NOT the Gregorian year. */
    int day;           /* 0..363, or 0..370 in a long year */
    int64_t ns_of_day; /* 0 .. 86 399 999 999 999 */
    int weekday;       /* 0 = Monday .. 6 = Sunday */
    int week;          /* day / 7: 0..51, or 0..52 in a long year */
    int quarter;       /* day / 91: 0..3; 4 means the leap week */
    int leap_week;     /* 1 if day >= 364 */
    int long_year;     /* 1 if the week-year has 371 days */
    int64_t mjd_day;   /* unix_day + 40587 */
} emt_fields_t;

/* ---- instants ---------------------------------------------------------- */

emt_wide_t emt_wide_from_unix_ns(int64_t unix_ns);            /* never fails */
int emt_wide_to_unix_ns(emt_wide_t t, int64_t *unix_ns);     /* EMT_ERANGE if it does not fit */
int emt_wide_valid(emt_wide_t t);                             /* 1 or 0 */
int emt_wide_cmp(emt_wide_t a, emt_wide_t b);                 /* -1, 0, 1 */

/* ---- calendar ---------------------------------------------------------- */

/* Unix day of day 0 of a week-year (the Monday of the week containing 4 January). */
int emt_year_start(int64_t week_year, int64_t *unix_day);
/* 364 or 371; negative emt_err if week_year is out of range. */
int emt_year_length(int64_t week_year);
/* 1, 0, or negative emt_err. */
int emt_is_long_year(int64_t week_year);

int emt_fields_from_unix_ns(int64_t unix_ns, emt_fields_t *out); /* never fails for non-NULL out */
int emt_fields_from_wide(emt_wide_t t, emt_fields_t *out);
/* EMT_ENODAY if the day does not exist in that week-year, EMT_EINVAL for a bad
 * ns_of_day, EMT_ERANGE if the week-year (or, for the int64 form, the instant) is out of range. */
int emt_fields_to_wide(int64_t week_year, int day, int64_t ns_of_day, emt_wide_t *out);
int emt_fields_to_unix_ns(int64_t week_year, int day, int64_t ns_of_day, int64_t *unix_ns);

/* ---- arithmetic -------------------------------------------------------- */

typedef enum emt_overflow { EMT_CLAMP = 0, EMT_REJECT = 1 } emt_overflow;

/* "n years later" keeps the day number.  A leap-week day (364..370) landing in a
 * short year becomes day 363 with EMT_CLAMP (and *clamped, if non-NULL, is set
 * to 1), or fails with EMT_ENODAY with EMT_REJECT. */
int emt_plus_years(int64_t week_year, int day, int64_t n, emt_overflow mode,
                   int64_t *out_week_year, int *out_day, int *clamped);
/* The same on an instant; the time of day is kept. */
int emt_add_years(int64_t unix_ns, int64_t n, emt_overflow mode, int64_t *out);
int emt_wide_add_years(emt_wide_t t, int64_t n, emt_overflow mode, emt_wide_t *out);

/* Checked addition on the instant.  EMT_ERANGE instead of wrapping. */
int emt_add_ns(int64_t unix_ns, int64_t delta_ns, int64_t *out);
int emt_add_days(int64_t unix_ns, int64_t days, int64_t *out);
int emt_add_weeks(int64_t unix_ns, int64_t weeks, int64_t *out);
int emt_diff_ns(int64_t a, int64_t b, int64_t *out); /* a - b */
int emt_wide_add_days(emt_wide_t t, int64_t days, emt_wide_t *out);
int emt_wide_add_ns(emt_wide_t t, int64_t delta_ns, emt_wide_t *out);

/* ---- formatting (fractions are TRUNCATED, never rounded) ---------------- */

typedef enum emt_form {
    EMT_FORM_STAMP = 0,  /* 2026@346.53412   precision 0..18 (0 gives the date, 2026@346) */
    EMT_FORM_RESTRICTED, /* 2026emt346.53412 precision 0..18 */
    EMT_FORM_URL,        /* 2026%40346.53412 precision 0..18 */
    EMT_FORM_SHORT,      /* @346.534         precision 0..18.  DISPLAY ONLY, never parsed */
    EMT_FORM_TIME,       /* 534emt, 534.12emt precision 3..18 */
    EMT_FORM_CLOCK,      /* .534             precision 1..18.  DISPLAY ONLY */
    EMT_FORM_MJD         /* mjd61384.53412   precision 0..18 */
} emt_form;

#define EMT_DEFAULT_STAMP_PRECISION 5
#define EMT_DEFAULT_MJD_PRECISION 5
#define EMT_DEFAULT_TIME_PRECISION 3

int emt_format(char *buf, size_t size, emt_form form, int64_t unix_ns, int precision);
int emt_format_wide(char *buf, size_t size, emt_form form, emt_wide_t t, int precision);

int emt_format_stamp(char *buf, size_t size, int64_t unix_ns, int precision);
int emt_format_date(char *buf, size_t size, int64_t unix_ns); /* 2026@346 */
int emt_format_restricted(char *buf, size_t size, int64_t unix_ns, int precision);
int emt_format_url(char *buf, size_t size, int64_t unix_ns, int precision);
int emt_format_short(char *buf, size_t size, int64_t unix_ns, int precision);
int emt_format_time(char *buf, size_t size, int64_t unix_ns, int precision);
int emt_format_clock(char *buf, size_t size, int64_t unix_ns, int precision);
int emt_format_mjd(char *buf, size_t size, int64_t unix_ns, int precision);

/* A time alone from nanoseconds of day (0 <= ns_of_day < EMT_NS_PER_DAY). */
int emt_format_time_of_day(char *buf, size_t size, int64_t ns_of_day, int precision);

/* strftime-like templates.  %[N]X where N is a precision:
 *   %S stamp (5)      %E date            %R restricted (5)   %U URL form (5)
 *   %h short (3)      %T time alone (3)  %C clock face (3)   %J day count (5)
 *   %Y week-year      %D day (000-370)   %m milliday (000-999)
 *   %F fraction digits of the day (3)    %w weekday (0-6)    %W week (00-52)
 *   %Q quarter (0-3, 4 = leap week)      %A Monday..Sunday   %a Mon..Sun
 *   %L 1 in the leap week, else 0        %G 371 or 364 (length of the week-year)
 *   %I ISO 8601 UTC, N fractional-second digits (0)          %u Unix seconds
 *   %v spoken English, "five thirty-four E M T"
 *   %n newline   %t tab   %% percent
 * Unknown directives give EMT_ESYNTAX. */
int emt_format_template(char *buf, size_t size, const char *tmpl, int64_t unix_ns);
int emt_format_template_wide(char *buf, size_t size, const char *tmpl, emt_wide_t t);

/* ISO 8601 UTC, e.g. 2026-12-10T12:48:57Z; subsec_digits 0..9.  For interchange
 * with systems that do not speak EMT.  Years outside 0000..9999 use the expanded
 * form with a sign. */
int emt_format_iso8601(char *buf, size_t size, int64_t unix_ns, int subsec_digits);
int emt_format_iso8601_wide(char *buf, size_t size, emt_wide_t t, int subsec_digits);

/* ---- parsing (strict; the whole string must match) ---------------------- */

/* Stamp ("2026@346.534"), restricted form ("2026emt346.534") or day count
 * ("mjd61384.534", "MJD 61384.534").  A written value names an interval,
 * [U, U + 1) * 10^-p day; the result is the EARLIEST whole nanosecond inside it, or,
 * if the interval is narrower than a nanosecond and holds none, the floor of its start.
 * So format(parse(s), p) == s for every s a formatter can produce, parse(format(t, p)) <= t,
 * and 14 or more fraction digits carry a nanosecond instant exactly.  Up to 11 digits the
 * interval starts on a whole nanosecond and the result is simply that start.
 * The _n forms take an explicit length and do not need a NUL. */
int emt_parse(const char *s, int64_t *unix_ns);
int emt_parse_n(const char *s, size_t len, int64_t *unix_ns);
int emt_parse_wide(const char *s, emt_wide_t *out);
int emt_parse_wide_n(const char *s, size_t len, emt_wide_t *out);

/* As emt_parse, and also accepts "%40" in place of "@". */
int emt_parse_url(const char *s, int64_t *unix_ns);
int emt_parse_url_n(const char *s, size_t len, int64_t *unix_ns);
int emt_parse_url_wide_n(const char *s, size_t len, emt_wide_t *out);

/* "534emt", "534.12emt", "534 EMT" -> nanoseconds of day.  A time alone is not an instant. */
int emt_parse_time(const char *s, int64_t *ns_of_day);
int emt_parse_time_n(const char *s, size_t len, int64_t *ns_of_day);

/* ---- durations ---------------------------------------------------------- */

typedef enum emt_unit {
    EMT_UNIT_DAY = 0,  /* "d"  */
    EMT_UNIT_MILLIDAY, /* "md" */
    EMT_UNIT_MICRODAY  /* "ud" (always written in ASCII) */
} emt_unit;

#define EMT_NS_PER_MILLIDAY INT64_C(86400000000)
#define EMT_NS_PER_MICRODAY INT64_C(86400000)

/* "0.062d", "62.5md", "62500ud".  Truncated toward zero.  precision 0..18.
 * The longest result is 40 characters; EMT_BUFSIZE is enough. */
int emt_format_duration(char *buf, size_t size, int64_t ns, emt_unit unit, int precision);

/* -?DIGITS[.DIGITS{1,18}](d|md|ud|µd), strict: no whitespace, no leading zeros beyond a
 * single 0.  Signed nanoseconds by the same rule as for instants, applied to the
 * magnitude: the smallest magnitude inside the written interval, else truncated toward
 * zero.  So format(parse(s)) == s and 14 fraction digits of a day are exact.
 * EMT_ERANGE if the result does not fit int64 nanoseconds (about +-106 751 days). */
int emt_parse_duration(const char *s, int64_t *ns);
int emt_parse_duration_n(const char *s, size_t len, int64_t *ns);

/* ---- spoken English (SPEC section 3) ------------------------------------- */

/* 534 -> "five thirty-four E M T"; 500 -> "five hundred E M T"; 505 -> "five oh five E M T";
 * 041 -> "zero forty-one E M T".  millidays 0..999, else EMT_EINVAL.  At most 29 characters. */
int emt_spoken(char *buf, size_t size, int millidays);
/* The same for the milliday (truncated) of an instant. */
int emt_format_spoken(char *buf, size_t size, int64_t unix_ns);

/* ---- proleptic Gregorian helpers (for adapters; UTC) --------------------- */

int64_t emt_unix_day_from_civil(int64_t greg_year, int month, int mday);
void emt_civil_from_unix_day(int64_t unix_day, int64_t *greg_year, int *month, int *mday);

#ifdef __cplusplus
}
#endif

#endif /* EMT_H */
