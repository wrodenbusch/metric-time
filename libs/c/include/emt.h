/* SPDX-License-Identifier: MIT OR Apache-2.0 */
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
 *   count from 0 for arithmetic (week, weekday, quarter); the 1-based display
 *   labels (SPEC section 3a) are iso_week, iso_weekday, quarter_number and
 *   week_of_quarter.  Show those to people: "Thursday - week 50 - Q4".
 *
 * RETURN VALUES
 *   Formatters return the number of characters written (excluding the NUL), or a
 *   negative emt_err.  Unlike snprintf they never truncate: if the buffer is too
 *   small they return EMT_ENOSPC and write "".  On any error the buffer holds ""
 *   (if size > 0).  A buffer of EMT_BUFSIZE always suffices.
 *   Everything else returns EMT_OK (0) or a negative emt_err.
 *
 * VERSIONS AND ABI
 *   EMT_VERSION_* describe the header; emt_version() the library actually linked.
 *   During 0.x every minor release may change the ABI (structs passed by pointer may
 *   grow): the shared library's SONAME carries major.minor (libemt.so.0.1), so a
 *   program built against 0.1 never silently loads 0.2.
 */
#ifndef EMT_H
#define EMT_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define EMT_VERSION_MAJOR 0
#define EMT_VERSION_MINOR 1
#define EMT_VERSION_PATCH 0
#define EMT_VERSION_STRING "0.1.0"
/* major * 10000 + minor * 100 + patch, for #if */
#define EMT_VERSION_NUMBER (EMT_VERSION_MAJOR * 10000 + EMT_VERSION_MINOR * 100 + EMT_VERSION_PATCH)
#define EMT_SPEC_VERSION "1.0-draft7"

#define EMT_NS_PER_DAY INT64_C(86400000000000)
#define EMT_MJD_UNIX_EPOCH 40587 /* MJD of 1970-01-01 */
#define EMT_MAX_FRACTION_DIGITS 18
#define EMT_WEEK_YEAR_MIN INT64_C(-999999999)
#define EMT_WEEK_YEAR_MAX INT64_C(999999999)
/* The unix_day range of emt_wide_t: day 0 of week-year -999 999 999 to the last day of
 * week-year 999 999 999.  emt_wide_valid() accepts exactly this range, so every valid
 * emt_wide_t can be formatted. */
#define EMT_WIDE_UNIX_DAY_MIN INT64_C(-365243219162)
#define EMT_WIDE_UNIX_DAY_MAX INT64_C(365241780473)

/* A buffer of this size holds any single written form at any precision. */
#define EMT_BUFSIZE 48

typedef enum emt_err {
    EMT_OK = 0,
    EMT_EINVAL = -1,  /* bad argument (precision, NULL pointer, field out of range) */
    EMT_ERANGE = -2,  /* instant or result outside the representable range */
    EMT_ESYNTAX = -3, /* string is not a valid Earth Metric Time form */
    EMT_ENODAY = -4,  /* well-formed, but that day does not exist in that week-year */
    EMT_ENOSPC = -5,  /* output buffer too small */
    EMT_ESYS = -6     /* the operating system call failed (emt_now) */
} emt_err;

const char *emt_strerror(int err);
/* The version of the library linked at run time, e.g. "0.1.0"; compare with EMT_VERSION_STRING. */
const char *emt_version(void);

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
    /* 1-based display labels (SPEC section 3a).  Use these, not week/weekday/quarter, in
     * anything a person reads. */
    int iso_week;        /* week + 1: 1..53, the ISO 8601 week number */
    int iso_weekday;     /* weekday + 1: 1 = Monday .. 7 = Sunday */
    int quarter_number;  /* quarter + 1: 1..4; 0 in the leap week, which has no quarter */
    int week_of_quarter; /* 1..13; 0 in the leap week */
    int moon;            /* draft 7: day / 28 + 1, 1..13; 0 in the leap week */
    int day_of_moon;     /* day % 28 + 1, 1..28; 0 in the leap week */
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
 *   %F fraction digits of the day (3)    %A Monday..Sunday   %a Mon..Sun
 *   Display labels, counted from 1 (SPEC section 3a):
 *   %V ISO week (1-53)   %i ISO weekday (1 = Monday .. 7)
 *   %q quarter number (1-4; empty in the leap week)
 *   %k week of the quarter (1-13; empty in the leap week)
 *   %P display line, "Thursday \u00b7 week 50 \u00b7 Q4" or "Thursday \u00b7 leap week"
 *   Arithmetic fields, counted from 0 (do not show these to people as week/quarter numbers):
 *   %w weekday (0-6)     %W week (00-52)     %Q quarter (0-3, 4 = leap week)
 *   %L 1 in the leap week, else 0        %G 371 or 364 (length of the week-year)
 *   %I ISO 8601 UTC, N fractional-second digits (0)          %u Unix seconds
 *   %v spoken English, "five thirty-four E M T"
 *   %n newline   %t tab   %% percent
 * Unknown directives give EMT_ESYNTAX; a precision on a directive that takes none
 * (e.g. %5Y) gives EMT_EINVAL. */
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
int emt_parse_url_wide(const char *s, emt_wide_t *out);
int emt_parse_url_wide_n(const char *s, size_t len, emt_wide_t *out);

/* "534emt", "534.12emt", "534 EMT" -> nanoseconds of day.  A time alone is not an instant. */
int emt_parse_time(const char *s, int64_t *ns_of_day);
int emt_parse_time_n(const char *s, size_t len, int64_t *ns_of_day);

/* ---- durations ---------------------------------------------------------- */

/* The five units of duration (SPEC section 3b), in integer nanoseconds. */
#define EMT_DAY INT64_C(86400000000000)    /* d   24 h */
#define EMT_DECIDAY INT64_C(8640000000000) /* dd  2 h 24 min ("deci") */
#define EMT_CENTIDAY INT64_C(864000000000) /* cd  14 min 24 s ("centi") */
#define EMT_MILLIDAY INT64_C(86400000000)  /* md  86.4 s ("milli") */
#define EMT_MICRODAY INT64_C(86400000)     /* ud  0.0864 s ("micro"); also written µd */

/* Values are stable: DECIDAY and CENTIDAY were added in draft 7 after MICRODAY. */
typedef enum emt_unit {
    EMT_UNIT_AUTO = -1, /* only for emt_duration_words: the largest unit holding one whole */
    EMT_UNIT_DAY = 0,   /* "d"  */
    EMT_UNIT_MILLIDAY,  /* "md" */
    EMT_UNIT_MICRODAY,  /* "ud" (always written in ASCII) */
    EMT_UNIT_DECIDAY,   /* "dd" */
    EMT_UNIT_CENTIDAY   /* "cd" */
} emt_unit;

#define EMT_NS_PER_DECIDAY EMT_DECIDAY
#define EMT_NS_PER_CENTIDAY EMT_CENTIDAY
#define EMT_NS_PER_MILLIDAY EMT_MILLIDAY
#define EMT_NS_PER_MICRODAY EMT_MICRODAY

/* "0.062d", "2cd", "62.5md", "62500ud".  Truncated toward zero.  precision 0..18.
 * The longest result is 40 characters; EMT_BUFSIZE is enough. */
int emt_format_duration(char *buf, size_t size, int64_t ns, emt_unit unit, int precision);

/* -?DIGITS[.DIGITS{1,18}](d|dd|cd|md|ud|µd), strict: no whitespace, no leading zeros beyond a
 * single 0.  Signed nanoseconds by the same rule as for instants, applied to the
 * magnitude: the smallest magnitude inside the written interval, else truncated toward
 * zero.  So format(parse(s)) == s and 14 fraction digits of a day are exact.
 * EMT_ERANGE if the result does not fit int64 nanoseconds (about +-106 751 days). */
int emt_parse_duration(const char *s, int64_t *ns);
int emt_parse_duration_n(const char *s, size_t len, int64_t *ns);

/* Durations in words (SPEC section 3b).  The number is exactly emt_format_duration's
 * (truncated toward zero, `precision` decimals), then a space and the unit's name:
 *   EMT_DURATION_SHORT   day/days, deci, centi, milli, micro (no plural): "2 centi"
 *   EMT_DURATION_FORMAL  day/days, deciday/decidays, ... microday/microdays: "2 centidays"
 * The singular is used only when the number is exactly 1 or -1 ("1.0 days").
 * unit EMT_UNIT_AUTO picks the largest unit of which |ns| holds at least one whole
 * (d, dd, cd, md, else ud): 30 minutes is "2 centi".  Every result fits EMT_BUFSIZE. */
typedef enum emt_duration_style { EMT_DURATION_SHORT = 0, EMT_DURATION_FORMAL } emt_duration_style;
int emt_duration_words(char *buf, size_t size, int64_t ns, emt_unit unit, emt_duration_style style, int precision);
/* Strict inverse of emt_duration_words, both styles: exact lower case and one space;
 * a singular name only with the number 1 or -1, a plural name never with them.  The
 * number follows emt_parse_duration's rules and the result its earliest-instant rule. */
int emt_parse_duration_words(const char *s, int64_t *ns);
int emt_parse_duration_words_n(const char *s, size_t len, int64_t *ns);

/* ---- spoken English (SPEC section 3) ------------------------------------- */

/* 534 -> "five thirty-four E M T"; 500 -> "five hundred E M T"; 505 -> "five oh five E M T";
 * 041 -> "zero forty-one E M T".  millidays 0..999, else EMT_EINVAL.  At most 29 characters. */
int emt_spoken(char *buf, size_t size, int millidays);
/* The same for the milliday (truncated) of an instant. */
int emt_format_spoken(char *buf, size_t size, int64_t unix_ns);

/* ---- weeks, quarters and dates in words (SPEC section 3a, English) ---- */

/* The 1-based display labels of a day of a week-year (reference: labels). */
typedef struct emt_labels_t {
    int iso_week;             /* 1..53 */
    int iso_weekday;          /* 1 = Monday .. 7 = Sunday */
    int quarter_number;       /* 1..4; 0 in the leap week ("none") */
    int week_of_quarter;      /* 1..13; 0 in the leap week ("none") */
    int moon;                 /* 1..13; 0 in the leap week ("none") */
    int day_of_moon;          /* 1..28; 0 in the leap week ("none") */
    int leap_week;            /* 1 for days 364..370 */
    const char *weekday_name; /* "Monday" .. "Sunday" */
} emt_labels_t;

/* EMT_ENODAY if the day does not exist in that week-year, EMT_ERANGE for the week-year. */
int emt_labels(int64_t week_year, int day, emt_labels_t *out);
/* "Monday" .. "Sunday" for iso_weekday 1..7; NULL otherwise. */
const char *emt_weekday_name(int iso_weekday);
/* "1st", "2nd", "11th", "23rd" ... for n >= 0. */
int emt_ordinal(char *buf, size_t size, int n);

/* Written-out forms, exactly the reference's wording (reference: words).  For 2026@346:
 *   EMT_WORDS_DAY      "2026 day 346"
 *   EMT_WORDS_QUARTER  "the 11th Thursday of Q4 2026"        leap week: "leap Thursday 2026"
 *   EMT_WORDS_SEASON   "the 11th Thursday of Fall 2026"      leap week: "leap Thursday 2026"
 *   EMT_WORDS_YEAR     "the 50th Thursday of 2026"
 *   EMT_WORDS_WEEK     "Thursday of week 50, 2026"
 *   EMT_WORDS_DISPLAY  "Thursday \u00b7 week 50 \u00b7 Q4"  leap week: "Thursday \u00b7 leap week"
 *   EMT_WORDS_MOON     "moon 13, day 11, 2026"               leap week: "leap Thursday 2026"
 * Moons (draft 7, optional) are 13 four-week labels: moon = day / 28 + 1, and every moon
 * begins on a Monday.  Quarters stay the primary division; never mix the two in one date.
 * The display line contains U+00B7 MIDDLE DOT, written as UTF-8 (2 bytes).  Every result
 * fits EMT_BUFSIZE.  Season names are for casual use; schedules and software use Q1-Q4. */
typedef enum emt_words_style {
    EMT_WORDS_DAY = 0,
    EMT_WORDS_QUARTER,
    EMT_WORDS_SEASON,
    EMT_WORDS_YEAR,
    EMT_WORDS_WEEK,
    EMT_WORDS_DISPLAY,
    EMT_WORDS_MOON /* draft 7: "moon 13, day 11, 2026"; leap week: "leap Thursday 2026" */
} emt_words_style;

int emt_words(char *buf, size_t size, int64_t week_year, int day, emt_words_style style);
int emt_format_words(char *buf, size_t size, int64_t unix_ns, emt_words_style style);
int emt_format_words_wide(char *buf, size_t size, emt_wide_t t, emt_words_style style);

/* Strict inverse of emt_words for the day, quarter, season, year, week, moon and leap forms
 * ("Autumn" is accepted as well as "Fall"; the display line is not a date and is not
 * read).  Exact casing and single spaces; the ordinal suffix must be the right one.
 * EMT_ESYNTAX if it is not one of those forms, EMT_ENODAY if the day does not exist in
 * that week-year, EMT_ERANGE beyond week-years +-999 999 999.  Free-form English is out
 * of scope. */
int emt_parse_words(const char *s, int64_t *week_year, int *day);
int emt_parse_words_n(const char *s, size_t len, int64_t *week_year, int *day);

/* Recurrences.  n counts from 1, or from the end when negative (-1 is the last).
 * The day number of the nth given weekday (iso_weekday 1 = Monday .. 7) of a quarter
 * (quarter_number 1..4; n = 1..13 or -1..-13).  EMT_EINVAL for an argument out of range. */
int emt_nth_weekday_of_quarter(int64_t week_year, int quarter_number, int n, int iso_weekday, int *day);
/* The same in a whole week-year: n = 1..52 (53 in a long year), or -1..-52/-53. */
int emt_nth_weekday_of_year(int64_t week_year, int n, int iso_weekday, int *day);
/* The start (00:00 UTC) of the next nth-weekday-of-the-quarter strictly after an instant:
 * "every third Monday of the quarter" is n = 3, iso_weekday = 1. */
int emt_next_quarterly(int64_t after_unix_ns, int n, int iso_weekday, int64_t *out);
int emt_next_quarterly_wide(emt_wide_t after, int n, int iso_weekday, emt_wide_t *out);

/* ---- proleptic Gregorian helpers (for adapters; UTC) --------------------- */

/* Checked: EMT_EINVAL for a month outside 1..12, a day that the month does not have, or
 * a NULL unix_day; EMT_ERANGE beyond the limits below (generous: about 1e15 years). */
#define EMT_CIVIL_YEAR_LIMIT INT64_C(1000000000000000)
#define EMT_CIVIL_DAY_LIMIT INT64_C(366000000000000000)
int emt_unix_day_from_civil(int64_t greg_year, int month, int mday, int64_t *unix_day);
/* EMT_ERANGE if |unix_day| > EMT_CIVIL_DAY_LIMIT.  Any output pointer may be NULL. */
int emt_civil_from_unix_day(int64_t unix_day, int64_t *greg_year, int *month, int *mday);

#ifdef __cplusplus
}
#endif

#endif /* EMT_H */
