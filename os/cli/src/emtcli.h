/* emt - the Earth Metric Time command-line tool.  Shared declarations. */
#ifndef EMTCLI_H
#define EMTCLI_H

#if defined(__APPLE__)
#define _DARWIN_C_SOURCE 1
#elif !defined(_GNU_SOURCE)
#define _GNU_SOURCE 1 /* getopt_long, adjtimex, clock_nanosleep */
#endif

#include "emt.h"
#include "emt_adapters.h"

#include <stdio.h>

#define EXIT_FAIL 1
#define EXIT_USAGE 2

extern const char *progname;

/* ---- when.c: everything a user may type to name an instant ---- */

enum when_kind {
    WHEN_NOW,
    WHEN_STAMP,  /* 2026@346.534, 2026emt346.534, 2026%40346.534 */
    WHEN_MJD,    /* mjd61384.534 */
    WHEN_TIME,   /* 534emt: a time alone; the day is taken from the context */
    WHEN_ISO,    /* 2026-12-10T12:48:57Z and friends */
    WHEN_CLOCK,  /* 12:48[:57]: an hours-and-minutes time alone */
    WHEN_UNIX,   /* unix:1796906937.6 */
    WHEN_WORDS   /* "the 11th Thursday of Q4 2026", "2026 day 346": a whole day */
};

typedef struct when_t {
    emt_wide_t t;       /* the instant (start of the named interval) */
    enum when_kind kind;
    int precision;      /* fraction-of-day digits the user wrote (EMT forms), else -1 */
    int has_offset;     /* a +DURATION / -DURATION suffix was applied */
    int day_implied;    /* the input named only a time of day */
    int64_t ns_of_day;  /* for day_implied inputs: the time of day named, before any offset */
} when_t;

/* Returns 0, or -1 with a message in err. `local` makes zoneless ISO input local time. */
int parse_when(const char *s, int local, emt_wide_t now, when_t *out, char *err, size_t errsz);
/* A time of day only: 534emt, or HH:MM[:SS] (UTC, or local when `local`).  0 or -1. */
int parse_time_of_day(const char *s, int64_t *ns_of_day, char *err, size_t errsz);

emt_wide_t wide_now(void);
#if defined(__GNUC__) || defined(__clang__)
__attribute__((noreturn, format(printf, 2, 3)))
#endif
void die(int code, const char *fmt, ...);
void warnx_(const char *fmt, ...);
/* seconds east of UTC at an instant in the system time zone; 0 on failure */
long local_offset_seconds(emt_wide_t t, char *abbrev, size_t abbrevsz);
/* ISO 8601 with the local UTC offset, e.g. 2026-12-10T06:48:57-06:00 */
int format_iso_local(char *buf, size_t size, emt_wide_t t, int subsec_digits);
/* sleep until an absolute CLOCK_REALTIME instant; returns early only on error */
int sleep_until(int64_t unix_ns);
/* Print s quoted for /bin/sh if it needs it. */
void put_shell_quoted(FILE *fp, const char *s);

/* "+12.345 s" from nanoseconds, by integer arithmetic (truncated to the millisecond) */
const char *fmt_seconds(char *buf, size_t size, int64_t ns);
const char *fmt_unix_seconds(char *buf, size_t size, emt_wide_t t, int digits);

/* The shortest time alone / stamp that parses back to exactly this value (3..18 digits). */
const char *exact_time(char *buf, size_t size, int64_t ns_of_day);
const char *exact_stamp(char *buf, size_t size, int64_t unix_ns);

/* ---- subcommands ---- */
int cmd_cal(int argc, char **argv);
int cmd_watch(int argc, char **argv);
int cmd_explain(int argc, char **argv);
int cmd_next(int argc, char **argv);
int cmd_at(int argc, char **argv);
int cmd_timer(int argc, char **argv);
int cmd_cron(int argc, char **argv);
int cmd_filter(int argc, char **argv);
int cmd_is(int argc, char **argv);
int cmd_diff(int argc, char **argv);
int cmd_add(int argc, char **argv);

#endif
