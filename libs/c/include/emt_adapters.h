/* SPDX-License-Identifier: MIT OR Apache-2.0 */
/*
 * libemt adapters for the C/POSIX time types.  Every conversion goes through the
 * instant (Unix nanoseconds); nothing copies a year number between calendars.
 *
 *   time_t           seconds          emt_from_time_t / emt_to_time_t (floors)
 *   struct timespec  nanoseconds      emt_from_timespec / emt_to_timespec (exact)
 *   struct timeval   microseconds     emt_from_timeval / emt_to_timeval (floors)
 *   struct tm (UTC)  seconds          emt_from_tm_utc / emt_to_tm_utc (floors)
 *
 * struct tm carries tm_year, the *Gregorian* year minus 1900.  It is not the EMT
 * week_year; use emt_fields_from_unix_ns() for that.
 *
 * All return EMT_OK or EMT_ERANGE (value does not fit the destination type) /
 * EMT_EINVAL (NULL pointer, tv_nsec or tv_usec out of range).
 */
#ifndef EMT_ADAPTERS_H
#define EMT_ADAPTERS_H

#include "emt.h"

#include <time.h>
#ifndef _WIN32
#include <sys/time.h>
#endif

#ifdef __cplusplus
extern "C" {
#endif

/* Declared here as well: under strict -std=c99 (no _POSIX_C_SOURCE), <time.h> does not
 * declare struct timespec, and the prototypes below would otherwise each introduce a new,
 * incompatible struct type scoped to the parameter list. */
struct timespec;
struct timeval;
struct tm;

int emt_from_time_t(time_t t, int64_t *unix_ns);
int emt_to_time_t(int64_t unix_ns, time_t *t);

int emt_from_timespec(const struct timespec *ts, int64_t *unix_ns);
int emt_to_timespec(int64_t unix_ns, struct timespec *ts);

#ifndef _WIN32
int emt_from_timeval(const struct timeval *tv, int64_t *unix_ns);
int emt_to_timeval(int64_t unix_ns, struct timeval *tv);
#endif

/* Like timegm(): reads tm_year, tm_mon, tm_mday, tm_hour, tm_min, tm_sec as UTC,
 * normalising out-of-range values; ignores tm_wday, tm_yday, tm_isdst. */
int emt_from_tm_utc(const struct tm *tm, int64_t *unix_ns);
/* Like gmtime_r(): fills every standard field; tm_isdst = 0. */
int emt_to_tm_utc(int64_t unix_ns, struct tm *tm);

/* The current instant: CLOCK_REALTIME, or GetSystemTimeAsFileTime on Windows (100 ns). */
int emt_now(int64_t *unix_ns); /* EMT_ESYS if the clock cannot be read */

#ifdef __cplusplus
}
#endif

#endif /* EMT_ADAPTERS_H */
