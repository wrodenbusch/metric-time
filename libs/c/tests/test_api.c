/* SPDX-License-Identifier: MIT OR Apache-2.0 */
/* Edge cases of the libemt API that the shared vectors do not reach:
 * int64 limits, buffer handling, argument validation, templates, ISO 8601,
 * duration parsing (an extension), checked arithmetic and the adapters. */
#define _POSIX_C_SOURCE 200809L
#include "emt.h"
#include "emt_adapters.h"

#include <stdio.h>
#include <string.h>

static int checks, failures;

#define CHECK(cond) \
    do { \
        checks++; \
        if (!(cond)) { \
            failures++; \
            fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #cond); \
        } \
    } while (0)

#define STR_EQ(got, want) \
    do { \
        checks++; \
        if (strcmp((got), (want)) != 0) { \
            failures++; \
            fprintf(stderr, "FAIL line %d: got '%s' want '%s'\n", __LINE__, (got), (want)); \
        } \
    } while (0)

int main(void)
{
    char b[128], small[8];
    int64_t t = INT64_C(1796906947968000000); /* 2026@346.53412 */
    int64_t r, wy;
    emt_wide_t w, w2;
    emt_fields_t f;
    int d, clamped, rc;

    /* --- the int64 limits (expected strings computed with reference/emt_ref.py) --- */
    CHECK(emt_format_stamp(b, sizeof b, INT64_MIN, 18) > 0);
    STR_EQ(b, "1677@260.008832699354074074");
    CHECK(emt_format_stamp(b, sizeof b, INT64_MAX, 18) > 0);
    STR_EQ(b, "2262@102.991167300645914351");
    emt_format_mjd(b, sizeof b, INT64_MIN, 18);
    STR_EQ(b, "mjd-66164.991167300645925926");
    emt_format_mjd(b, sizeof b, INT64_MAX, 18);
    STR_EQ(b, "mjd147338.991167300645914351");
    CHECK(emt_fields_from_unix_ns(INT64_MIN, &f) == EMT_OK && f.week_year == 1677 && f.day == 260);
    CHECK(emt_fields_to_unix_ns(f.week_year, f.day, f.ns_of_day, &r) == EMT_OK && r == INT64_MIN);
    CHECK(emt_fields_from_unix_ns(INT64_MAX, &f) == EMT_OK && f.week_year == 2262 && f.day == 102);
    CHECK(emt_fields_to_unix_ns(f.week_year, f.day, f.ns_of_day, &r) == EMT_OK && r == INT64_MAX);
    /* one day beyond either end does not fit and says so */
    CHECK(emt_fields_to_unix_ns(2262, 103, 0, &r) == EMT_ERANGE);
    CHECK(emt_fields_to_unix_ns(1677, 259, 0, &r) == EMT_ERANGE);
    CHECK(emt_parse("2262@103", &r) == EMT_ERANGE);
    CHECK(emt_parse("2262@102.9", &r) == EMT_OK);
    CHECK(emt_parse("1677@260.008", &r) == EMT_ERANGE); /* the START of that milliday is before INT64_MIN */
    CHECK(emt_parse("1677@260.009", &r) == EMT_OK);
    CHECK(emt_parse("9999@000", &r) == EMT_ERANGE);
    CHECK(emt_parse_wide("9999@000", &w) == EMT_OK);

    /* --- the wide limits --- */
    CHECK(emt_fields_to_wide(EMT_WEEK_YEAR_MAX, 0, 0, &w) == EMT_OK && w.unix_day == INT64_C(365241780110));
    CHECK(emt_fields_to_wide(EMT_WEEK_YEAR_MIN, 0, 0, &w2) == EMT_OK && w2.unix_day == INT64_C(-365243219162));
    CHECK(emt_fields_to_wide(EMT_WEEK_YEAR_MAX + 1, 0, 0, &w) == EMT_ERANGE);
    CHECK(emt_fields_to_wide(EMT_WEEK_YEAR_MIN - 1, 0, 0, &w) == EMT_ERANGE);
    CHECK(emt_parse_wide("999999999@000", &w) == EMT_OK);
    CHECK(emt_parse_wide("1000000000@000", &w) == EMT_ERANGE);
    CHECK(emt_parse_wide("-999999999@000.5", &w) == EMT_OK);
    CHECK(emt_format_wide(b, sizeof b, EMT_FORM_RESTRICTED, w, 18) == 35);
    STR_EQ(b, "-999999999emt000.500000000000000000");
    CHECK(emt_format_wide(b, EMT_BUFSIZE, EMT_FORM_URL, w, 18) == 35);
    CHECK(emt_format_wide(b, EMT_BUFSIZE, EMT_FORM_MJD, w, 18) > 0 && strlen(b) < EMT_BUFSIZE);
    CHECK(emt_parse_wide(b, &w2) == EMT_OK && emt_wide_cmp(w, w2) == 0);
    CHECK(emt_parse_wide("mjd999999999999", &w) == EMT_ERANGE);
    CHECK(emt_parse_wide("mjd9999999999999999999999999999", &w) == EMT_ERANGE);
    w.unix_day = INT64_MAX;
    w.ns_of_day = 0;
    CHECK(emt_fields_from_wide(w, &f) == EMT_ERANGE);
    CHECK(emt_format_wide(b, sizeof b, EMT_FORM_STAMP, w, 3) == EMT_ERANGE && b[0] == '\0');
    w.unix_day = 0;
    w.ns_of_day = EMT_NS_PER_DAY;
    CHECK(emt_fields_from_wide(w, &f) == EMT_EINVAL);
    CHECK(emt_wide_to_unix_ns(w, &r) == EMT_EINVAL);

    /* --- buffers --- */
    CHECK(emt_format_stamp(b, sizeof b, t, 5) == 14);
    STR_EQ(b, "2026@346.53412");
    CHECK(emt_format_stamp(b, 15, t, 5) == 14); /* exactly fits */
    strcpy(small, "junk");
    CHECK(emt_format_stamp(small, sizeof small, t, 5) == EMT_ENOSPC && small[0] == '\0');
    CHECK(emt_format_stamp(b, 14, t, 5) == EMT_ENOSPC);
    CHECK(emt_format_stamp(b, 0, t, 5) == EMT_ENOSPC);
    CHECK(emt_format_stamp(NULL, 0, t, 5) == EMT_ENOSPC);
    CHECK(emt_format_template(small, sizeof small, "%S and more", t) == EMT_ENOSPC && small[0] == '\0');

    /* --- precision limits --- */
    CHECK(emt_format_stamp(b, sizeof b, t, -1) == EMT_EINVAL);
    CHECK(emt_format_stamp(b, sizeof b, t, 19) == EMT_EINVAL);
    CHECK(emt_format_time(b, sizeof b, t, 2) == EMT_EINVAL); /* a time alone has at least three digits */
    CHECK(emt_format_time(b, sizeof b, t, 3) == 6);
    STR_EQ(b, "534emt");
    CHECK(emt_format_clock(b, sizeof b, t, 0) == EMT_EINVAL);
    CHECK(emt_format_clock(b, sizeof b, t, 1) == 2);
    STR_EQ(b, ".5");
    CHECK(emt_format_short(b, sizeof b, t, 0) == 4);
    STR_EQ(b, "@346");
    CHECK(emt_format_mjd(b, sizeof b, t, 0) == 8);
    STR_EQ(b, "mjd61384");
    CHECK(emt_format(b, sizeof b, (emt_form)99, t, 3) == EMT_EINVAL);
    CHECK(emt_format_time_of_day(b, sizeof b, INT64_C(46147968000000), 5) == 9);
    STR_EQ(b, "534.12emt");
    CHECK(emt_format_time_of_day(b, sizeof b, EMT_NS_PER_DAY, 3) == EMT_EINVAL);
    CHECK(emt_format_time_of_day(b, sizeof b, -1, 3) == EMT_EINVAL);

    /* --- truncation, never rounding --- */
    CHECK(emt_parse("2026@346.9999", &r) == EMT_OK);
    emt_format_stamp(b, sizeof b, r, 3);
    STR_EQ(b, "2026@346.999");
    emt_format_stamp(b, sizeof b, -1, 3); /* the last nanosecond of 1969 */
    STR_EQ(b, "1970@002.999");
    emt_format_stamp(b, sizeof b, 0, 3);
    STR_EQ(b, "1970@003.000");
    emt_format_mjd(b, sizeof b, -1, 3);
    STR_EQ(b, "mjd40586.999");

    /* --- templates --- */
    CHECK(emt_format_template(b, sizeof b, "%S|%3S|%E|%R|%U|%h|%T|%5T|%C|%J", t) > 0);
    STR_EQ(b, "2026@346.53412|2026@346.534|2026@346|2026emt346.53412|2026%40346.53412|@346.534|534emt|534.12emt|.534|mjd61384.53412");
    CHECK(emt_format_template(b, sizeof b, "%Y %D %m %F %5F %w %W %Q %A %a %L %G", t) > 0);
    STR_EQ(b, "2026 346 534 534 53412 3 49 3 Thursday Thu 0 371");
    CHECK(emt_format_template(b, sizeof b, "%I %3I %u%n%t%%", t) > 0);
    STR_EQ(b, "2026-12-10T12:49:07Z 2026-12-10T12:49:07.968Z 1796906947\n\t%");
    CHECK(emt_format_template(b, sizeof b, "", t) == 0);
    CHECK(emt_format_template(b, sizeof b, "%z", t) == EMT_ESYNTAX);
    CHECK(emt_format_template(b, sizeof b, "50%", t) == EMT_ESYNTAX);
    CHECK(emt_format_template(b, sizeof b, "%19S", t) == EMT_EINVAL);
    CHECK(emt_format_template(b, sizeof b, "%2T", t) == EMT_EINVAL);
    CHECK(emt_format_template(b, sizeof b, "%123S", t) == EMT_EINVAL);
    CHECK(emt_format_template(b, sizeof b, NULL, t) == EMT_EINVAL);
    CHECK(emt_parse("2027@000", &r) == EMT_OK); /* 2027-01-04 */
    emt_format_template(b, sizeof b, "%I %L %Q", r - 1);
    STR_EQ(b, "2027-01-03T23:59:59Z 1 4"); /* 3 January 2027 is still week-year 2026, in the leap week */
    emt_format_template(b, sizeof b, "%u", INT64_C(-1));
    STR_EQ(b, "-1");
    emt_format_template(b, sizeof b, "%u", INT64_C(-1000000001));
    STR_EQ(b, "-2"); /* floored */

    /* --- ISO 8601 --- */
    CHECK(emt_format_iso8601(b, sizeof b, 0, 9) == 30);
    STR_EQ(b, "1970-01-01T00:00:00.000000000Z");
    emt_format_iso8601(b, sizeof b, -1, 9);
    STR_EQ(b, "1969-12-31T23:59:59.999999999Z");
    CHECK(emt_format_iso8601(b, sizeof b, 0, 10) == EMT_EINVAL);
    CHECK(emt_parse_wide("10000@000", &w) == EMT_OK);
    emt_format_iso8601_wide(b, sizeof b, w, 0);
    STR_EQ(b, "+10000-01-03T00:00:00Z");
    CHECK(emt_parse_wide("-0001@000", &w) == EMT_OK);
    emt_format_iso8601_wide(b, sizeof b, w, 0);
    STR_EQ(b, "-0001-01-04T00:00:00Z");

    /* --- arithmetic --- */
    CHECK(emt_add_days(t, 1, &r) == EMT_OK && r == t + EMT_NS_PER_DAY);
    CHECK(emt_add_weeks(t, -2, &r) == EMT_OK && r == t - 14 * EMT_NS_PER_DAY);
    CHECK(emt_add_ns(INT64_MAX, 1, &r) == EMT_ERANGE);
    CHECK(emt_add_ns(INT64_MIN, -1, &r) == EMT_ERANGE);
    CHECK(emt_add_days(t, INT64_MAX, &r) == EMT_ERANGE);
    CHECK(emt_add_days(t, 106752, &r) == EMT_ERANGE);
    CHECK(emt_add_weeks(t, INT64_MIN, &r) == EMT_ERANGE);
    CHECK(emt_diff_ns(INT64_MAX, -1, &r) == EMT_ERANGE);
    CHECK(emt_diff_ns(INT64_MIN, 1, &r) == EMT_ERANGE);
    CHECK(emt_diff_ns(INT64_MIN, INT64_MIN, &r) == EMT_OK && r == 0);
    CHECK(emt_diff_ns(-1, INT64_MAX, &r) == EMT_OK && r == INT64_MIN);
    CHECK(emt_add_years(t, 1, EMT_CLAMP, &r) == EMT_OK);
    emt_format_stamp(b, sizeof b, r, 5);
    STR_EQ(b, "2027@346.53412");
    CHECK(emt_parse("2026@370.25", &r) == EMT_OK && emt_add_years(r, 1, EMT_CLAMP, &r) == EMT_OK);
    emt_format_stamp(b, sizeof b, r, 2);
    STR_EQ(b, "2027@363.25");
    CHECK(emt_parse("2026@370.25", &r) == EMT_OK && emt_add_years(r, 1, EMT_REJECT, &r) == EMT_ENODAY);
    CHECK(emt_add_years(t, 1000, EMT_CLAMP, &r) == EMT_ERANGE);
    CHECK(emt_plus_years(2026, 371, 1, EMT_CLAMP, &wy, &d, &clamped) == EMT_ENODAY);
    CHECK(emt_plus_years(2026, 0, INT64_MAX, EMT_CLAMP, &wy, &d, NULL) == EMT_ERANGE);
    CHECK(emt_plus_years(2026, 0, 1, EMT_CLAMP, &wy, &d, NULL) == EMT_OK && wy == 2027 && d == 0);
    w = emt_wide_from_unix_ns(t);
    CHECK(emt_wide_add_days(w, 400000, &w2) == EMT_OK && w2.unix_day == w.unix_day + 400000);
    CHECK(emt_wide_add_ns(w, -EMT_NS_PER_DAY - 1, &w2) == EMT_OK && w2.unix_day == w.unix_day - 1 &&
          w2.ns_of_day == w.ns_of_day - 1);
    CHECK(emt_wide_add_ns(w, INT64_MIN, &w2) == EMT_OK && emt_wide_add_ns(w2, INT64_MAX, &w2) == EMT_OK &&
          emt_wide_add_ns(w2, 1, &w2) == EMT_OK && emt_wide_cmp(w, w2) == 0);
    CHECK(emt_wide_add_days(w, INT64_MAX, &w2) == EMT_ERANGE);
    CHECK(emt_year_length(EMT_WEEK_YEAR_MAX + 1) == EMT_ERANGE);

    /* --- durations --- */
    emt_format_duration(b, sizeof b, INT64_MIN, EMT_UNIT_MICRODAY, 18);
    STR_EQ(b, "-106751991167.300645925925925925ud");
    emt_format_duration(b, sizeof b, INT64_MAX, EMT_UNIT_DAY, 18);
    STR_EQ(b, "106751.991167300645914351d");
    CHECK(emt_format_duration(b, EMT_BUFSIZE, INT64_MIN, EMT_UNIT_MILLIDAY, 18) > 0);
    CHECK(emt_format_duration(b, sizeof b, 1, EMT_UNIT_DAY, 19) == EMT_EINVAL);
    CHECK(emt_format_duration(b, sizeof b, 1, (emt_unit)7, 3) == EMT_EINVAL);
    emt_format_duration(b, sizeof b, -1, EMT_UNIT_DAY, 3);
    STR_EQ(b, "0.000d"); /* no negative zero */
    CHECK(emt_parse_duration("62.5md", &r) == EMT_OK && r == INT64_C(5400000000000));
    CHECK(emt_parse_duration("-62.5md", &r) == EMT_OK && r == INT64_C(-5400000000000));
    CHECK(emt_parse_duration("0.0625d", &r) == EMT_OK && r == INT64_C(5400000000000));
    CHECK(emt_parse_duration("10ud", &r) == EMT_OK && r == INT64_C(864000000));
    CHECK(emt_parse_duration("10\xc2\xb5" "d", &r) == EMT_OK && r == INT64_C(864000000));
    CHECK(emt_parse_duration("0.00001ud", &r) == EMT_OK && r == 864);
    /* [86.4, 172.8) ns: the earliest whole nanosecond inside is 87 */
    CHECK(emt_parse_duration("0.000001ud", &r) == EMT_OK && r == 87);
    CHECK(emt_parse_duration("-0.000001ud", &r) == EMT_OK && r == -87); /* the rule is on the magnitude */
    /* [0.0864, 0.1728) ns holds no whole nanosecond: truncated toward zero */
    CHECK(emt_parse_duration("0.000000001ud", &r) == EMT_OK && r == 0);
    CHECK(emt_parse_duration("-0d", &r) == EMT_OK && r == 0);
    CHECK(emt_parse_duration("7d", &r) == EMT_OK && r == 7 * EMT_NS_PER_DAY);
    CHECK(emt_parse_duration("106751d", &r) == EMT_OK);
    CHECK(emt_parse_duration("106752d", &r) == EMT_ERANGE);
    CHECK(emt_parse_duration("106751.999999999999999999d", &r) == EMT_ERANGE);
    CHECK(emt_parse_duration("9999999999999999999d", &r) == EMT_ERANGE);
    /* INT64_MIN is a valid negative duration; its positive mirror is out of range */
    CHECK(emt_parse_duration("-106751991167.30064592ud", &r) == EMT_OK && r == INT64_MIN);
    CHECK(emt_parse_duration("-106751.991167300645926d", &r) == EMT_OK && r == INT64_MIN);
    CHECK(emt_parse_duration("106751991167.30064592ud", &r) == EMT_ERANGE);
    CHECK(emt_parse_duration("106751.991167300645926d", &r) == EMT_ERANGE);
    CHECK(emt_parse_duration("-106751991167.30064593ud", &r) == EMT_ERANGE);
    {
        static const char *const bad[] = {"", "d", "5", "5 d", "5D", "5md ", " 5md", "+5md", "5.md", ".5md",
                                          "05md", "5kd", "5.1234567890123456789d", "5Cd", "5ddd", "5dc", "1e3d"};
        size_t i;
        for (i = 0; i < sizeof bad / sizeof *bad; i++)
            CHECK(emt_parse_duration(bad[i], &r) == EMT_ESYNTAX);
    }
    {
        /* 14 or more digits of a day carry a nanosecond duration exactly */
        static const int64_t v[] = {0, 1, -1, 86400, 123456789012345, -123456789012345, INT64_MAX, INT64_MIN + 1, INT64_MIN};
        size_t i;
        for (i = 0; i < sizeof v / sizeof *v; i++) {
            CHECK(emt_format_duration(b, sizeof b, v[i], EMT_UNIT_DAY, 18) > 0);
            rc = emt_parse_duration(b, &r);
            CHECK(rc == EMT_OK && r == v[i]);
        }
    }

    /* --- the earliest-instant rule --- */
    CHECK(emt_parse("2026@346.999999999999", &r) == EMT_OK && r == INT64_C(1796947199999999914)); /* start is ...913.6 */
    CHECK(emt_parse("2026@346.000000000000000001", &r) == EMT_OK && r == INT64_C(1796860800000000000)); /* no ns inside: floor */
    CHECK(emt_parse("mjd-1.000000000001", &r) == EMT_OK && r == INT64_C(-3506803200000000086));
    CHECK(emt_parse("mjd-1.00000000000002", &r) == EMT_OK && r == INT64_C(-3506803200000000001));
    CHECK(emt_parse_time("999.999999999988425emt", &r) == EMT_OK && r == EMT_NS_PER_DAY - 1);
    CHECK(emt_parse("2262@102.991167300645914351", &r) == EMT_OK && r == INT64_MAX);
    CHECK(emt_parse("1677@260.008832699354074074", &r) == EMT_OK && r == INT64_MIN);
    CHECK(emt_parse("mjd-66164.991167300645925926", &r) == EMT_OK && r == INT64_MIN);

    /* --- spoken --- */
    CHECK(emt_spoken(b, sizeof b, 534) == 22);
    STR_EQ(b, "five thirty-four E M T");
    emt_spoken(b, sizeof b, 0);
    STR_EQ(b, "zero hundred E M T");
    emt_spoken(b, sizeof b, 505);
    STR_EQ(b, "five oh five E M T");
    emt_spoken(b, sizeof b, 41);
    STR_EQ(b, "zero forty-one E M T");
    emt_spoken(b, sizeof b, 777);
    STR_EQ(b, "seven seventy-seven E M T");
    CHECK(emt_spoken(b, 30, 777) == 25 && emt_spoken(b, 25, 777) == EMT_ENOSPC);
    CHECK(emt_spoken(b, sizeof b, 1000) == EMT_EINVAL && emt_spoken(b, sizeof b, -1) == EMT_EINVAL);
    emt_format_spoken(b, sizeof b, t);
    STR_EQ(b, "five thirty-four E M T");
    emt_format_template(b, sizeof b, "%T is %v", t);
    STR_EQ(b, "534emt is five thirty-four E M T");

    /* --- NULL handling --- */
    CHECK(emt_parse(NULL, &r) == EMT_EINVAL && emt_parse("2026@346", NULL) == EMT_EINVAL);
    CHECK(emt_parse_time(NULL, &r) == EMT_EINVAL && emt_parse_time("534emt", NULL) == EMT_EINVAL);
    CHECK(emt_parse_duration(NULL, &r) == EMT_EINVAL);
    CHECK(emt_fields_from_unix_ns(0, NULL) == EMT_EINVAL);
    CHECK(emt_year_start(2026, NULL) == EMT_EINVAL);
    CHECK(emt_parse_n("2026@346.534xyz", 12, &r) == EMT_OK); /* explicit length, no NUL needed */
    CHECK(emt_parse_n("2026@346\0", 9, &r) == EMT_ESYNTAX);  /* an embedded NUL is not part of a stamp */
    CHECK(strcmp(emt_strerror(EMT_ENODAY), "no such day in that week-year") == 0);
    CHECK(strcmp(emt_strerror(-99), "unknown error") == 0);

    /* --- adapters --- */
    {
        struct timespec ts;
#ifndef _WIN32
        struct timeval tv;
#endif
        struct tm tm;
        time_t tt;
        CHECK(emt_to_timespec(-1, &ts) == EMT_OK && ts.tv_sec == -1 && ts.tv_nsec == 999999999);
        CHECK(emt_from_timespec(&ts, &r) == EMT_OK && r == -1);
#ifndef _WIN32
        CHECK(emt_to_timeval(-1, &tv) == EMT_OK && tv.tv_sec == -1 && tv.tv_usec == 999999);
        tv.tv_usec = -1;
        CHECK(emt_from_timeval(&tv, &r) == EMT_EINVAL);
#endif
        CHECK(emt_to_time_t(-1, &tt) == EMT_OK && tt == -1); /* floor, not truncation */
        ts.tv_nsec = 1000000000;
        CHECK(emt_from_timespec(&ts, &r) == EMT_EINVAL);
        ts.tv_sec = (time_t)INT64_C(9223372037);
        ts.tv_nsec = 0;
        CHECK(emt_from_timespec(&ts, &r) == EMT_ERANGE);
        ts.tv_sec = (time_t)INT64_C(9223372036);
        ts.tv_nsec = 854775807;
        CHECK(emt_from_timespec(&ts, &r) == EMT_OK && r == INT64_MAX);
        ts.tv_nsec = 854775808;
        CHECK(emt_from_timespec(&ts, &r) == EMT_ERANGE);
        ts.tv_sec = (time_t)INT64_C(-9223372037);
        ts.tv_nsec = 145224192;
        CHECK(emt_from_timespec(&ts, &r) == EMT_OK && r == INT64_MIN);
        ts.tv_nsec = 145224191;
        CHECK(emt_from_timespec(&ts, &r) == EMT_ERANGE);
        CHECK(emt_to_timespec(INT64_MIN, &ts) == EMT_OK && emt_from_timespec(&ts, &r) == EMT_OK && r == INT64_MIN);
        CHECK(emt_from_time_t((time_t)INT64_C(9223372037), &r) == EMT_ERANGE);

        /* 1 January 2027 is in week-year 2026: tm_year is the Gregorian year, week_year is not. */
        memset(&tm, 0, sizeof tm);
        tm.tm_year = 127;
        tm.tm_mon = 0;
        tm.tm_mday = 1;
        CHECK(emt_from_tm_utc(&tm, &r) == EMT_OK);
        emt_format_date(b, sizeof b, r);
        STR_EQ(b, "2026@368");
        /* normalisation like timegm: month 12 of 2026 is January 2027, day 0 is the last of the month before */
        tm.tm_year = 126;
        tm.tm_mon = 12;
        tm.tm_mday = 1;
        tm.tm_hour = 24;
        tm.tm_sec = -86400;
        CHECK(emt_from_tm_utc(&tm, &wy) == EMT_OK && wy == r);
        tm.tm_year = 127;
        tm.tm_mon = -1;
        tm.tm_mday = 32;
        tm.tm_hour = 0;
        tm.tm_sec = 0;
        CHECK(emt_from_tm_utc(&tm, &wy) == EMT_OK && wy == r);
        CHECK(emt_to_tm_utc(r, &tm) == EMT_OK && tm.tm_year == 127 && tm.tm_mon == 0 && tm.tm_mday == 1 &&
              tm.tm_wday == 5 && tm.tm_yday == 0);
        CHECK(emt_now(&r) == EMT_OK && r > INT64_C(1700000000000000000));
        CHECK(emt_now(NULL) == EMT_EINVAL);
    }

    /* --- review S8: version macros agree with the linked library --- */
    STR_EQ(emt_version(), EMT_VERSION_STRING);
    CHECK(EMT_VERSION_NUMBER == EMT_VERSION_MAJOR * 10000 + EMT_VERSION_MINOR * 100 + EMT_VERSION_PATCH);
    sprintf(b, "%d.%d.%d", EMT_VERSION_MAJOR, EMT_VERSION_MINOR, EMT_VERSION_PATCH);
    STR_EQ(b, EMT_VERSION_STRING);
    STR_EQ(emt_strerror(EMT_ESYS), "system call failed");

    /* --- review S9: NUL-terminated URL parser for the wide range --- */
    CHECK(emt_parse_url_wide("2026%40346.534", &w) == EMT_OK && emt_parse_wide("2026@346.534", &w2) == EMT_OK &&
          emt_wide_cmp(w, w2) == 0);
    CHECK(emt_parse_url_wide("10000%40000", &w) == EMT_OK);
    CHECK(emt_parse_url_wide(NULL, &w) == EMT_EINVAL);

    /* --- review S10: emt_wide_valid accepts exactly what the formatters accept --- */
    {
        emt_wide_t e, o;
        e.ns_of_day = 0;
        e.unix_day = INT64_C(365900000000); /* about week-year 1.0018e9: was valid=1 but unformattable */
        CHECK(!emt_wide_valid(e));
        e.unix_day = EMT_WIDE_UNIX_DAY_MAX;
        CHECK(emt_wide_valid(e) && emt_format_wide(b, sizeof b, EMT_FORM_STAMP, e, 0) > 0);
        STR_EQ(b, "999999999@363");
        CHECK(emt_wide_add_days(e, 1, &o) == EMT_ERANGE);
        CHECK(emt_wide_add_ns(e, EMT_NS_PER_DAY, &o) == EMT_ERANGE);
        e.unix_day = EMT_WIDE_UNIX_DAY_MIN;
        CHECK(emt_wide_valid(e) && emt_format_wide(b, sizeof b, EMT_FORM_STAMP, e, 0) > 0);
        STR_EQ(b, "-999999999@000");
        CHECK(emt_wide_add_ns(e, -1, &o) == EMT_ERANGE);
        CHECK(emt_wide_add_days(e, -1, &o) == EMT_ERANGE);
        e.unix_day = EMT_WIDE_UNIX_DAY_MAX + 1;
        CHECK(!emt_wide_valid(e) && emt_format_wide(b, sizeof b, EMT_FORM_STAMP, e, 0) == EMT_ERANGE);
    }

    /* --- review S7: the public Gregorian helpers are checked (UBSan found overflow before) --- */
    {
        int64_t gy, ud = 0;
        int mo, md;
        CHECK(emt_unix_day_from_civil(2027, 1, 1, &ud) == EMT_OK && ud == 20819);
        CHECK(emt_unix_day_from_civil(2024, 2, 29, &ud) == EMT_OK);
        CHECK(emt_unix_day_from_civil(2026, 2, 29, &ud) == EMT_EINVAL);
        CHECK(emt_unix_day_from_civil(1900, 2, 29, &ud) == EMT_EINVAL);
        CHECK(emt_unix_day_from_civil(2000, 2, 29, &ud) == EMT_OK);
        CHECK(emt_unix_day_from_civil(-4, 2, 29, &ud) == EMT_OK);
        CHECK(emt_unix_day_from_civil(2026, 0, 1, &ud) == EMT_EINVAL);
        CHECK(emt_unix_day_from_civil(2026, 13, 1, &ud) == EMT_EINVAL);
        CHECK(emt_unix_day_from_civil(2026, -2147483647 - 1, 1, &ud) == EMT_EINVAL);
        CHECK(emt_unix_day_from_civil(2026, 4, 31, &ud) == EMT_EINVAL);
        CHECK(emt_unix_day_from_civil(2026, 4, 0, &ud) == EMT_EINVAL);
        CHECK(emt_unix_day_from_civil(2026, 4, 1, NULL) == EMT_EINVAL);
        CHECK(emt_unix_day_from_civil(INT64_MAX / 2, 1, 1, &ud) == EMT_ERANGE);
        CHECK(emt_unix_day_from_civil(INT64_MIN, 1, 1, &ud) == EMT_ERANGE);
        CHECK(emt_unix_day_from_civil(EMT_CIVIL_YEAR_LIMIT, 12, 31, &ud) == EMT_OK &&
              emt_civil_from_unix_day(ud, &gy, &mo, &md) == EMT_OK && gy == EMT_CIVIL_YEAR_LIMIT && mo == 12 && md == 31);
        CHECK(emt_unix_day_from_civil(-EMT_CIVIL_YEAR_LIMIT, 1, 1, &ud) == EMT_OK &&
              emt_civil_from_unix_day(ud, &gy, &mo, &md) == EMT_OK && gy == -EMT_CIVIL_YEAR_LIMIT && mo == 1 && md == 1);
        CHECK(emt_civil_from_unix_day(INT64_MAX, &gy, &mo, &md) == EMT_ERANGE);
        CHECK(emt_civil_from_unix_day(INT64_MIN, &gy, &mo, &md) == EMT_ERANGE);
        CHECK(emt_civil_from_unix_day(EMT_CIVIL_DAY_LIMIT, &gy, NULL, NULL) == EMT_OK);
        CHECK(emt_civil_from_unix_day(-EMT_CIVIL_DAY_LIMIT, NULL, &mo, NULL) == EMT_OK);
        CHECK(emt_civil_from_unix_day(20819, &gy, &mo, &md) == EMT_OK && gy == 2027 && mo == 1 && md == 1);
    }

    /* --- draft 6: labels, words, reading words, recurrences --- */
    {
        emt_labels_t L;
        int64_t py;
        int pd, n;
        CHECK(emt_fields_from_unix_ns(t, &f) == EMT_OK && f.iso_week == 50 && f.iso_weekday == 4 &&
              f.quarter_number == 4 && f.week_of_quarter == 11);
        CHECK(emt_labels(2026, 364, &L) == EMT_OK && L.leap_week && L.quarter_number == 0 &&
              L.week_of_quarter == 0 && L.iso_week == 53 && strcmp(L.weekday_name, "Monday") == 0);
        CHECK(emt_labels(2025, 364, &L) == EMT_ENODAY);
        CHECK(emt_labels(2026, -1, &L) == EMT_ENODAY);
        CHECK(emt_labels(EMT_WEEK_YEAR_MAX + 1, 0, &L) == EMT_ERANGE);
        CHECK(emt_labels(2026, 0, NULL) == EMT_EINVAL);
        CHECK(emt_weekday_name(0) == NULL && emt_weekday_name(8) == NULL);
        STR_EQ(emt_weekday_name(7), "Sunday");
        for (n = 0; n < 125; n++) {
            static const char *const W[] = {"0th", "1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st",
                                            "22nd", "23rd", "101st", "111th", "112th", "120th", "121st"};
            static const int N[] = {0, 1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101, 111, 112, 120, 121};
            if ((size_t)n < sizeof N / sizeof N[0]) {
                emt_ordinal(b, sizeof b, N[n]);
                STR_EQ(b, W[n]);
            }
        }
        CHECK(emt_ordinal(b, sizeof b, -1) == EMT_EINVAL);
        CHECK(emt_format_words(b, sizeof b, t, EMT_WORDS_QUARTER) > 0);
        STR_EQ(b, "the 11th Thursday of Q4 2026");
        CHECK(emt_format_words(b, sizeof b, t, EMT_WORDS_DISPLAY) == 25);
        STR_EQ(b, "Thursday \xc2\xb7 week 50 \xc2\xb7 Q4");
        CHECK(emt_words(b, sizeof b, 2026, 346, (emt_words_style)99) == EMT_EINVAL && b[0] == '\0');
        CHECK(emt_words(b, sizeof b, 2025, 364, EMT_WORDS_DAY) == EMT_ENODAY);
        CHECK(emt_words(small, sizeof small, 2026, 346, EMT_WORDS_DAY) == EMT_ENOSPC && small[0] == '\0');
        /* the longest words: every one fits EMT_BUFSIZE */
        CHECK(emt_words(b, EMT_BUFSIZE, -999999999, 2, EMT_WORDS_SEASON) == 38);
        STR_EQ(b, "the 1st Wednesday of Winter -999999999");
        CHECK(emt_words(b, EMT_BUFSIZE, -999999998, 268, EMT_WORDS_SEASON) > 0);
        STR_EQ(b, "the 13th Wednesday of Summer -999999998");
        CHECK(emt_parse_words("the 11th Thursday of Q4 2026", &py, &pd) == EMT_OK && py == 2026 && pd == 346);
        CHECK(emt_parse_words("the 11th Thursday of Autumn 2026", &py, &pd) == EMT_OK && pd == 346);
        CHECK(emt_parse_words("the 1st Thursday of Spring 2026", &py, &pd) == EMT_OK && pd == 94);
        CHECK(emt_parse_words("-0001 day 000", &py, &pd) == EMT_OK && py == -1 && pd == 0);
        CHECK(emt_parse_words("999999999 day 000", &py, &pd) == EMT_OK && py == 999999999);
        CHECK(emt_parse_words("1000000000 day 000", &py, &pd) == EMT_ERANGE);
        CHECK(emt_parse_words("the 1st Monday of 02026", &py, &pd) == EMT_ESYNTAX);
        CHECK(emt_parse_words("the 54th Monday of 2026", &py, &pd) == EMT_ENODAY);
        CHECK(emt_parse_words("the 13th Sunday of Q4 2026", &py, &pd) == EMT_OK && pd == 363);
        CHECK(emt_parse_words("Thursday \xc2\xb7 week 50 \xc2\xb7 Q4", &py, &pd) == EMT_ESYNTAX);
        CHECK(emt_parse_words("", &py, &pd) == EMT_ESYNTAX);
        CHECK(emt_parse_words(" day 000", &py, &pd) == EMT_ESYNTAX);
        CHECK(emt_parse_words(NULL, &py, &pd) == EMT_EINVAL);
        CHECK(emt_parse_words_n("2026 day 346 and more", 12, &py, &pd) == EMT_OK && pd == 346);
        /* recurrences: "every third Monday of the quarter" is days 014, 105, 196, 287 */
        CHECK(emt_nth_weekday_of_quarter(2026, 2, 3, 1, &pd) == EMT_OK && pd == 105);
        CHECK(emt_nth_weekday_of_quarter(2026, 4, -1, 5, &pd) == EMT_OK && pd == 361);
        CHECK(emt_nth_weekday_of_quarter(2026, 0, 1, 1, &pd) == EMT_EINVAL);
        CHECK(emt_nth_weekday_of_quarter(2026, 1, 0, 1, &pd) == EMT_EINVAL);
        CHECK(emt_nth_weekday_of_quarter(2026, 1, 14, 1, &pd) == EMT_EINVAL);
        CHECK(emt_nth_weekday_of_quarter(2026, 1, 1, 8, &pd) == EMT_EINVAL);
        CHECK(emt_nth_weekday_of_year(2026, 53, 7, &pd) == EMT_OK && pd == 370);
        CHECK(emt_nth_weekday_of_year(2025, 53, 7, &pd) == EMT_EINVAL);
        CHECK(emt_nth_weekday_of_year(2025, -52, 1, &pd) == EMT_OK && pd == 0);
        CHECK(emt_next_quarterly(t, 3, 1, &r) == EMT_OK);
        CHECK(emt_fields_from_unix_ns(r, &f) == EMT_OK && f.week_year == 2027 && f.day == 14 && f.ns_of_day == 0);
        /* strictly after: from the very start of day 014 the next one is day 105 */
        CHECK(emt_next_quarterly(r, 3, 1, &r) == EMT_OK && emt_fields_from_unix_ns(r, &f) == EMT_OK && f.day == 105);
        CHECK(emt_next_quarterly(INT64_MAX, 1, 1, &r) == EMT_ERANGE);
        CHECK(emt_next_quarterly(t, 3, 0, &r) == EMT_EINVAL);
        /* templates: the 1-based labels, and a precision where none is taken */
        CHECK(emt_format_template(b, sizeof b, "%V %i %q %k|%P", t) > 0);
        STR_EQ(b, "50 4 4 11|Thursday \xc2\xb7 week 50 \xc2\xb7 Q4");
        CHECK(emt_fields_to_unix_ns(2026, 366, 0, &r) == EMT_OK);
        CHECK(emt_format_template(b, sizeof b, "%V %i [%q] [%k] %P", r) > 0);
        STR_EQ(b, "53 3 [] [] Wednesday \xc2\xb7 leap week");
        CHECK(emt_format_template(b, sizeof b, "%5Y", t) == EMT_EINVAL);
        CHECK(emt_format_template(b, sizeof b, "%7D", t) == EMT_EINVAL);
        CHECK(emt_format_template(b, sizeof b, "%3", t) == EMT_ESYNTAX);
    }

    /* --- draft 7: dd/cd, duration words, moons --- */
    {
        int64_t py;
        int pd;
        CHECK(emt_parse_duration("2cd", &r) == EMT_OK && r == 2 * EMT_CENTIDAY);
        CHECK(emt_parse_duration("1dd", &r) == EMT_OK && r == EMT_DECIDAY);
        CHECK(emt_format_duration(b, sizeof b, EMT_DAY, EMT_UNIT_CENTIDAY, 0) > 0);
        STR_EQ(b, "100cd");
        CHECK(emt_format_duration(b, sizeof b, 1, EMT_UNIT_AUTO, 0) == EMT_EINVAL);
        /* 30 minutes is "2 centi"; 3 hours "1 deci"; 36 hours "1 day" */
        emt_duration_words(b, sizeof b, INT64_C(1800000000000), EMT_UNIT_AUTO, EMT_DURATION_SHORT, 0);
        STR_EQ(b, "2 centi");
        emt_duration_words(b, sizeof b, INT64_C(10800000000000), EMT_UNIT_AUTO, EMT_DURATION_FORMAL, 0);
        STR_EQ(b, "1 deciday");
        emt_duration_words(b, sizeof b, INT64_C(-129600000000000), EMT_UNIT_AUTO, EMT_DURATION_FORMAL, 1);
        STR_EQ(b, "-1.5 days");
        emt_duration_words(b, sizeof b, -EMT_DAY, EMT_UNIT_DAY, EMT_DURATION_SHORT, 0);
        STR_EQ(b, "-1 day");
        emt_duration_words(b, sizeof b, EMT_DAY, EMT_UNIT_DAY, EMT_DURATION_SHORT, 1);
        STR_EQ(b, "1.0 days");
        /* the longest: INT64_MIN in microdays at 18 digits, formal; fits EMT_BUFSIZE */
        CHECK(emt_duration_words(b, EMT_BUFSIZE, INT64_MIN, EMT_UNIT_MICRODAY, EMT_DURATION_FORMAL, 18) > 0);
        CHECK(emt_duration_words(b, EMT_BUFSIZE, INT64_MIN, EMT_UNIT_AUTO, EMT_DURATION_FORMAL, 18) > 0);
        STR_EQ(b, "-106751.991167300645925925 days");
        CHECK(emt_duration_words(b, sizeof b, 1, (emt_unit)9, EMT_DURATION_SHORT, 0) == EMT_EINVAL && b[0] == '\0');
        CHECK(emt_duration_words(b, sizeof b, 1, EMT_UNIT_DAY, (emt_duration_style)2, 0) == EMT_EINVAL);
        CHECK(emt_duration_words(b, sizeof b, 1, EMT_UNIT_DAY, EMT_DURATION_SHORT, 19) == EMT_EINVAL);
        CHECK(emt_duration_words(small, sizeof small, EMT_DAY, EMT_UNIT_DAY, EMT_DURATION_FORMAL, 3) == EMT_ENOSPC);
        CHECK(emt_parse_duration_words("1 centi", &r) == EMT_OK && r == EMT_CENTIDAY);
        CHECK(emt_parse_duration_words("1 centidays", &r) == EMT_ESYNTAX);
        CHECK(emt_parse_duration_words("2 centiday", &r) == EMT_ESYNTAX);
        CHECK(emt_parse_duration_words("1.0 day", &r) == EMT_ESYNTAX);
        CHECK(emt_parse_duration_words("1.0 days", &r) == EMT_OK && r == EMT_DAY);
        CHECK(emt_parse_duration_words("-1 microday", &r) == EMT_OK && r == -EMT_MICRODAY);
        CHECK(emt_parse_duration_words("2 Centi", &r) == EMT_ESYNTAX);
        CHECK(emt_parse_duration_words("2 centis", &r) == EMT_ESYNTAX);
        CHECK(emt_parse_duration_words("2cd", &r) == EMT_ESYNTAX);
        CHECK(emt_parse_duration_words("99999999999999999999 days", &r) == EMT_ERANGE);
        CHECK(emt_parse_duration_words(NULL, &r) == EMT_EINVAL);
        /* moons */
        CHECK(emt_fields_from_unix_ns(t, &f) == EMT_OK && f.moon == 13 && f.day_of_moon == 11);
        emt_format_words(b, sizeof b, t, EMT_WORDS_MOON);
        STR_EQ(b, "moon 13, day 11, 2026");
        CHECK(emt_words(b, sizeof b, 2026, 94, EMT_WORDS_MOON) > 0);
        STR_EQ(b, "moon 4, day 11, 2026");
        CHECK(emt_words(b, sizeof b, 2026, 366, EMT_WORDS_MOON) > 0);
        STR_EQ(b, "leap Wednesday 2026");
        CHECK(emt_parse_words("moon 13, day 28, 2026", &py, &pd) == EMT_OK && pd == 363);
        CHECK(emt_parse_words("moon 13, day 29, 2026", &py, &pd) == EMT_ESYNTAX);
        CHECK(emt_parse_words("moon 01, day 1, 2026", &py, &pd) == EMT_ESYNTAX);
        CHECK(emt_parse_words("moon 1, day 1, 1000000000", &py, &pd) == EMT_ERANGE);
    }

    printf("test_api: %d checks, %d failures\n", checks, failures);
    return failures ? 1 : 0;
}
