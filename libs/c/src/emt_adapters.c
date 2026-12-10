/* SPDX-License-Identifier: MIT OR Apache-2.0 */
/* libemt adapters for time_t, struct timespec, struct timeval and struct tm (UTC). */
#if !defined(_WIN32) && !defined(_POSIX_C_SOURCE)
#define _POSIX_C_SOURCE 200809L
#endif

#include "emt_adapters.h"

#include <limits.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#endif

#define NS_PER_SEC INT64_C(1000000000)

static int64_t floordiv(int64_t a, int64_t b)
{
    int64_t q = a / b;
    if ((a % b != 0) && ((a < 0) != (b < 0)))
        q--;
    return q;
}

/* sec * 1e9 + nsec with 0 <= nsec < 1e9, or EMT_ERANGE. */
static int from_sec_nsec(int64_t sec, int64_t nsec, int64_t *unix_ns)
{
    if (sec > INT64_MAX / NS_PER_SEC || sec < INT64_MIN / NS_PER_SEC - 1)
        return EMT_ERANGE;
    if (sec >= 0) {
        *unix_ns = sec * NS_PER_SEC;
        return emt_add_ns(*unix_ns, nsec, unix_ns);
    }
    /* (sec + 1) * 1e9 + (nsec - 1e9): both terms representable. */
    return emt_add_ns((sec + 1) * NS_PER_SEC, nsec - NS_PER_SEC, unix_ns);
}

static void to_sec_nsec(int64_t unix_ns, int64_t *sec, int64_t *nsec)
{
    int64_t r = unix_ns % NS_PER_SEC; /* not ns - sec * 1e9: that product overflows near INT64_MIN */
    *sec = floordiv(unix_ns, NS_PER_SEC);
    *nsec = r < 0 ? r + NS_PER_SEC : r;
}

int emt_from_time_t(time_t t, int64_t *unix_ns)
{
    if (!unix_ns)
        return EMT_EINVAL;
    return from_sec_nsec((int64_t)t, 0, unix_ns);
}

int emt_to_time_t(int64_t unix_ns, time_t *t)
{
    int64_t sec, nsec;
    if (!t)
        return EMT_EINVAL;
    to_sec_nsec(unix_ns, &sec, &nsec);
    *t = (time_t)sec;
    if ((int64_t)*t != sec)
        return EMT_ERANGE; /* 32-bit time_t */
    return EMT_OK;
}

int emt_from_timespec(const struct timespec *ts, int64_t *unix_ns)
{
    if (!ts || !unix_ns || ts->tv_nsec < 0 || ts->tv_nsec >= NS_PER_SEC)
        return EMT_EINVAL;
    return from_sec_nsec((int64_t)ts->tv_sec, (int64_t)ts->tv_nsec, unix_ns);
}

int emt_to_timespec(int64_t unix_ns, struct timespec *ts)
{
    int64_t sec, nsec;
    if (!ts)
        return EMT_EINVAL;
    to_sec_nsec(unix_ns, &sec, &nsec);
    ts->tv_sec = (time_t)sec;
    if ((int64_t)ts->tv_sec != sec)
        return EMT_ERANGE;
    ts->tv_nsec = (long)nsec;
    return EMT_OK;
}

#ifndef _WIN32
int emt_from_timeval(const struct timeval *tv, int64_t *unix_ns)
{
    if (!tv || !unix_ns || tv->tv_usec < 0 || tv->tv_usec >= 1000000)
        return EMT_EINVAL;
    return from_sec_nsec((int64_t)tv->tv_sec, (int64_t)tv->tv_usec * 1000, unix_ns);
}

int emt_to_timeval(int64_t unix_ns, struct timeval *tv)
{
    int64_t sec, nsec;
    if (!tv)
        return EMT_EINVAL;
    to_sec_nsec(unix_ns, &sec, &nsec);
    tv->tv_sec = (time_t)sec;
    if ((int64_t)tv->tv_sec != sec)
        return EMT_ERANGE;
    tv->tv_usec = (int)(nsec / 1000); /* truncated, never rounded */
    return EMT_OK;
}
#endif

int emt_from_tm_utc(const struct tm *tm, int64_t *unix_ns)
{
    int64_t greg_year, mon, days, secs;
    if (!tm || !unix_ns)
        return EMT_EINVAL;
    /* Normalise the month first (tm_mon may be any int), then let day and time carry. */
    mon = tm->tm_mon;
    greg_year = (int64_t)tm->tm_year + 1900 + floordiv(mon, 12);
    mon -= floordiv(mon, 12) * 12;
    if (emt_unix_day_from_civil(greg_year, (int)mon + 1, 1, &days) != EMT_OK)
        return EMT_ERANGE;
    days += (int64_t)tm->tm_mday - 1;
    secs = days * 86400 + (int64_t)tm->tm_hour * 3600 + (int64_t)tm->tm_min * 60 + (int64_t)tm->tm_sec;
    return from_sec_nsec(secs, 0, unix_ns);
}

int emt_to_tm_utc(int64_t unix_ns, struct tm *tm)
{
    emt_wide_t w;
    int64_t greg_year, sod, jan1 = 0;
    int month, mday;
    if (!tm)
        return EMT_EINVAL;
    w = emt_wide_from_unix_ns(unix_ns);
    emt_civil_from_unix_day(w.unix_day, &greg_year, &month, &mday);
    sod = w.ns_of_day / NS_PER_SEC;
    tm->tm_year = (int)(greg_year - 1900);
    tm->tm_mon = month - 1;
    tm->tm_mday = mday;
    tm->tm_hour = (int)(sod / 3600);
    tm->tm_min = (int)(sod / 60 % 60);
    tm->tm_sec = (int)(sod % 60);
    tm->tm_wday = (int)(((w.unix_day % 7) + 7 + 4) % 7); /* 0 = Sunday; 1970-01-01 was a Thursday */
    emt_unix_day_from_civil(greg_year, 1, 1, &jan1);
    tm->tm_yday = (int)(w.unix_day - jan1);
    tm->tm_isdst = 0;
    return EMT_OK;
}

int emt_now(int64_t *unix_ns)
{
#if defined(_WIN32)
    /* FILETIME: 100 ns ticks since 1601-01-01.  Works with MSVC and MinGW alike. */
    FILETIME ft;
    uint64_t ticks;
    if (!unix_ns)
        return EMT_EINVAL;
    GetSystemTimeAsFileTime(&ft);
    ticks = ((uint64_t)ft.dwHighDateTime << 32) | (uint64_t)ft.dwLowDateTime;
    *unix_ns = (int64_t)(ticks - UINT64_C(116444736000000000)) * 100;
    return EMT_OK;
#else
    struct timespec ts;
    if (!unix_ns)
        return EMT_EINVAL;
    if (clock_gettime(CLOCK_REALTIME, &ts) != 0)
        return EMT_ESYS;
    return emt_from_timespec(&ts, unix_ns);
#endif
}
