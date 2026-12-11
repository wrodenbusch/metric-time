/* emt watch / explain / filter / is / diff */
#include "emtcli.h"

#include <errno.h>
#include <getopt.h>
#include <poll.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static const uint64_t P10[19] = {
    UINT64_C(1), UINT64_C(10), UINT64_C(100), UINT64_C(1000), UINT64_C(10000),
    UINT64_C(100000), UINT64_C(1000000), UINT64_C(10000000), UINT64_C(100000000),
    UINT64_C(1000000000), UINT64_C(10000000000), UINT64_C(100000000000),
    UINT64_C(1000000000000), UINT64_C(10000000000000), UINT64_C(100000000000000),
    UINT64_C(1000000000000000), UINT64_C(10000000000000000),
    UINT64_C(100000000000000000), UINT64_C(1000000000000000000)};

static int parse_precision(const char *s)
{
    char *end;
    long v = strtol(s, &end, 10);
    if (*end || end == s || v < 0 || v > 18)
        die(EXIT_USAGE, "precision must be 0..18");
    return (int)v;
}

/* ------------------------------------------------------------------ watch */

/* Sleep until an instant, but wake at once if whoever reads our output has gone away
 * (a status bar that exited, `| head -1`).  Otherwise a clock that ticks every 86.4 s
 * would linger that long before its next write failed.  Returns 1 if the reader is gone. */
static int sleep_until_or_hangup(int64_t unix_ns)
{
    for (;;) {
        int64_t now, left;
        struct pollfd pfd;
        int rc;
        if (emt_now(&now) != EMT_OK)
            return 0;
        left = unix_ns - now;
        if (left <= 0)
            return 0;
        if (left > INT64_C(10000000000))
            left = INT64_C(10000000000); /* slices: also notices a stepped clock */
        pfd.fd = STDOUT_FILENO;
        pfd.events = 0; /* POLLERR and POLLHUP are always reported */
        pfd.revents = 0;
        rc = poll(&pfd, 1, (int)((left + 999999) / 1000000));
        if (rc > 0 && (pfd.revents & (POLLERR | POLLHUP | POLLNVAL)))
            return 1;
        if (rc < 0 && errno != EINTR)
            return 0;
    }
}

static const char WATCH_USAGE[] =
    "Usage: emt watch [-p N] [-c COUNT] [+TEMPLATE]\n"
    "\n"
    "A running clock. It redraws exactly when the last shown digit changes:\n"
    "every milliday (86.4 s) at precision 3, every 0.864 s at the default precision 5.\n"
    "\n"
    "  -p, --precision=N   fraction digits, 0..18 (default 5)\n"
    "  -c, --count=COUNT   stop after COUNT readings\n"
    "  +TEMPLATE           as for 'emt'; redrawn at the rate of -p\n"
    "On a terminal the reading is redrawn in place; otherwise one line per reading.\n";

int cmd_watch(int argc, char **argv)
{
    static const struct option LONG[] = {{"precision", required_argument, NULL, 'p'},
                                         {"count", required_argument, NULL, 'c'},
                                         {"help", no_argument, NULL, 'h'},
                                         {NULL, 0, NULL, 0}};
    int precision = 5, c, tty = isatty(STDOUT_FILENO);
    long count = -1, shown = 0;
    const char *tmpl = NULL;
    int64_t tick;

    while ((c = getopt_long(argc, argv, "p:c:h", LONG, NULL)) != -1) {
        switch (c) {
        case 'p': precision = parse_precision(optarg); break;
        case 'c':
            count = atol(optarg);
            if (count < 1)
                die(EXIT_USAGE, "--count must be at least 1");
            break;
        case 'h': fputs(WATCH_USAGE, stdout); return 0;
        default: fputs(WATCH_USAGE, stderr); return EXIT_USAGE;
        }
    }
    if (optind < argc) {
        if (argv[optind][0] != '+' || optind + 1 < argc)
            die(EXIT_USAGE, "unexpected argument '%s'", argv[optind]);
        tmpl = argv[optind] + 1;
    }
    /* length of one unit of the last digit; never redraw more often than every millisecond */
    tick = precision <= 13 ? (int64_t)((uint64_t)EMT_NS_PER_DAY / P10[precision]) : 1;
    if (tick < 1000000)
        tick = 1000000;

    for (;;) {
        char out[1024];
        int64_t now, next;
        int rc;
        if (emt_now(&now) != EMT_OK)
            die(EXIT_FAIL, "cannot read the system clock");
        rc = tmpl ? emt_format_template(out, sizeof out, tmpl, now) : emt_format_stamp(out, sizeof out, now, precision);
        if (rc < 0)
            die(EXIT_USAGE, "bad template or precision: %s", emt_strerror(rc));
        if (tty)
            printf("\r%s\033[K", out);
        else
            printf("%s\n", out);
        fflush(stdout);
        if (count > 0 && ++shown >= count)
            break;
        /* the next boundary of the tick grid, measured from midnight UTC */
        {
            emt_wide_t w = emt_wide_from_unix_ns(now);
            next = now + (tick - w.ns_of_day % tick);
        }
        if (sleep_until_or_hangup(next))
            return 0;
    }
    if (tty)
        putchar('\n');
    return 0;
}

/* ------------------------------------------------------------------ explain */

static const char EXPLAIN_USAGE[] =
    "Usage: emt explain [-l] [WHEN]\n"
    "\n"
    "Say everything about an instant (default: now): the fields of the stamp, the\n"
    "interval it names, and the same instant in ISO 8601, Unix time, the Modified\n"
    "Julian Date and this machine's local wall-clock time.\n"
    "\n"
    "  -l, --local   read zoneless ISO input as local time (default: UTC)\n";

static const char *const WEEKDAYS[7] = {"Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"};

int cmd_explain(int argc, char **argv)
{
    static const struct option LONG[] = {{"local", no_argument, NULL, 'l'}, {"help", no_argument, NULL, 'h'}, {NULL, 0, NULL, 0}};
    char err[512], b[EMT_BUFSIZE], b2[EMT_BUFSIZE], iso[64], iso2[64], zone[32];
    emt_wide_t now = wide_now(), end;
    emt_fields_t f;
    when_t w;
    int local = 0, c, precision, rc;
    int64_t span, ns, now_ns;
    long off;

    while ((c = getopt_long(argc, argv, "lh", LONG, NULL)) != -1) {
        switch (c) {
        case 'l': local = 1; break;
        case 'h': fputs(EXPLAIN_USAGE, stdout); return 0;
        default: fputs(EXPLAIN_USAGE, stderr); return EXIT_USAGE;
        }
    }
    if (optind + 1 < argc)
        die(EXIT_USAGE, "explain takes one instant (quote it if it contains spaces)");
    if (parse_when(optind < argc ? argv[optind] : "now", local, now, &w, err, sizeof err))
        die(EXIT_USAGE, "%s", err);
    rc = emt_fields_from_wide(w.t, &f);
    if (rc)
        die(EXIT_FAIL, "%s", emt_strerror(rc));

    /* how finely the user named it: an EMT form names an interval; anything else is an instant */
    precision = (w.precision >= 0 && !w.has_offset) ? w.precision : -1;
    emt_format_wide(b, sizeof b, EMT_FORM_STAMP, w.t, precision >= 0 ? precision : 5);
    printf("%s\n", b);
    if (w.day_implied)
        printf("  (only a time of day was given; the day is today, UTC)\n");

    printf("  week-year  %lld, a %s year of %d days (days 000-%03d)\n", (long long)f.week_year,
           f.long_year ? "long" : "short", f.long_year ? 371 : 364, f.long_year ? 370 : 363);
    printf("             the ISO week-numbering year: not always the Gregorian year\n");
    if (f.leap_week)
        printf("  day        %03d: %s of week %d, in the leap week (days 364-370), which belongs\n"
               "             to no quarter\n", f.day, WEEKDAYS[f.weekday], f.iso_week);
    else
        printf("  day        %03d: %s, week %d, Q%d (week %d of the quarter's 13)\n", f.day, WEEKDAYS[f.weekday],
               f.iso_week, f.quarter_number, f.week_of_quarter);
    if (!f.leap_week)
        printf("             moon %d, day %d of the moon (13 four-week moons, an optional label)\n", f.moon,
               f.day_of_moon);
    printf("             weeks, weekdays and quarters are counted from 1 (week %d is the ISO week);\n"
           "             the day number counts from 0 (days elapsed). 0-based for arithmetic:\n"
           "             weekday %d, week %d, quarter %d%s\n", f.iso_week, f.weekday, f.week, f.quarter,
           f.leap_week ? " (4 = the leap week)" : "");
    {
        static const struct {
            emt_words_style style;
            const char *label;
        } WS[] = {{EMT_WORDS_DISPLAY, "display"}, {EMT_WORDS_QUARTER, "quarter"}, {EMT_WORDS_SEASON, "season"},
                  {EMT_WORDS_YEAR, "year"}, {EMT_WORDS_WEEK, "week"}, {EMT_WORDS_MOON, "moon"},
                  {EMT_WORDS_DAY, "day"}};
        size_t k;
        printf("  in words");
        for (k = 0; k < sizeof WS / sizeof *WS; k++) {
            if (k && (WS[k].style == EMT_WORDS_SEASON || WS[k].style == EMT_WORDS_MOON) && f.leap_week)
                continue; /* the leap week has no season or moon: same as the quarter form */
            emt_format_words_wide(b, sizeof b, w.t, WS[k].style);
            printf("%s%-8s %s\n", k ? "             " : "   ", WS[k].label, b);
        }
    }
    emt_format_wide(b, sizeof b, EMT_FORM_TIME, w.t, precision > 3 ? precision : 3);
    emt_format_wide(b2, sizeof b2, EMT_FORM_CLOCK, w.t, 5);
    printf("  time       %s: %s of the day has passed since 00:00 UTC\n", b, b2);
    emt_spoken(b, sizeof b, (int)(f.ns_of_day / EMT_NS_PER_MILLIDAY));
    printf("             said \"%s\"\n", b);

    if (precision >= 0) {
        span = precision <= 13 ? (int64_t)((uint64_t)EMT_NS_PER_DAY / P10[precision]) : 0;
        if (span > 0 && emt_wide_add_ns(w.t, span, &end) == EMT_OK) {
            emt_format_wide(b, sizeof b, EMT_FORM_STAMP, w.t, precision);
            emt_format_wide(b2, sizeof b2, EMT_FORM_STAMP, end, precision);
            emt_format_duration(iso, sizeof iso, span, span >= EMT_NS_PER_DAY ? EMT_UNIT_DAY : span >= EMT_NS_PER_MILLIDAY ? EMT_UNIT_MILLIDAY : EMT_UNIT_MICRODAY,
                                span >= EMT_NS_PER_MICRODAY ? 0 : 6);
            printf("  interval   it names the whole of %s up to, not including, %s;\n"
                   "             read back, it gives the earliest nanosecond of that\n", b, b2);
            {
                char words[EMT_BUFSIZE];
                emt_duration_words(words, sizeof words, span, EMT_UNIT_AUTO, EMT_DURATION_FORMAL, 0);
                printf("             (%s, %s = %s)\n", iso, words, fmt_seconds(iso2, sizeof iso2, span) + 1);
            }
        }
    }

    emt_format_iso8601_wide(iso, sizeof iso, w.t, 9);
    printf("  ISO 8601   %s\n", iso);
    if (emt_wide_to_unix_ns(w.t, &ns) == EMT_OK) {
        off = local_offset_seconds(w.t, zone, sizeof zone);
        if (format_iso_local(iso, sizeof iso, w.t, 0) > 0)
            printf("  local      %s %s  (this machine's zone; EMT itself has none)\n", iso, zone);
        (void)off;
        printf("  Unix       %s s\n", fmt_unix_seconds(iso2, sizeof iso2, w.t, 9));
    } else {
        printf("  Unix       outside 64-bit nanoseconds (1677..2262)\n");
    }
    emt_format_wide(b, sizeof b, EMT_FORM_MJD, w.t, 5);
    printf("  day count  %s  (Modified Julian Date)\n", b);
    emt_format_wide(b, sizeof b, EMT_FORM_RESTRICTED, w.t, 3);
    emt_format_wide(b2, sizeof b2, EMT_FORM_URL, w.t, 3);
    printf("  elsewhere  %s where '@' is not allowed; %s inside a URL\n", b, b2);

    if (w.kind != WHEN_NOW && emt_wide_to_unix_ns(w.t, &ns) == EMT_OK && emt_wide_to_unix_ns(now, &now_ns) == EMT_OK) {
        int64_t d = ns - now_ns;
        emt_format_duration(b, sizeof b, d < 0 ? -d : d, EMT_UNIT_DAY, 3);
        emt_duration_words(b2, sizeof b2, d < 0 ? -d : d, EMT_UNIT_AUTO, EMT_DURATION_SHORT, 0);
        printf("  from now   %s %s (%s)\n", b, d < 0 ? "ago" : "ahead", b2);
    }
    return 0;
}

/* ------------------------------------------------------------------ filter */

static const char FILTER_USAGE[] =
    "Usage: emt filter [-p N] [--assume-utc | --assume-local]\n"
    "\n"
    "Copy stdin to stdout, rewriting ISO 8601 timestamps as Earth Metric Time stamps.\n"
    "This is how programs that format time themselves (ls, journalctl, git, docker ...)\n"
    "can be read in EMT:\n"
    "    ls -l --time-style=+%FT%T%z | emt filter\n"
    "    journalctl -o short-iso | emt filter\n"
    "    git log --date=iso-strict | emt filter\n"
    "\n"
    "Rewritten: YYYY-MM-DD(T| )HH:MM[:SS[.fraction]] followed by Z, +HH:MM, +HHMM or +HH\n"
    "(optionally after one space). Timestamps without a UTC offset are ambiguous and are\n"
    "left alone unless you say what they are:\n"
    "      --assume-utc     zoneless timestamps are UTC\n"
    "      --assume-local   zoneless timestamps are this machine's local time\n"
    "  -p, --precision=N    fraction digits (default: 5 if the timestamp has seconds, else 3)\n"
    "Never use this on logs that machines read: keep those in ISO 8601 (SPEC section 4).\n";

static int dig(char c) { return c >= '0' && c <= '9'; }

/* Is there a timestamp at p?  If so return its length and the text to try parsing. */
static size_t match_timestamp(const char *p, size_t avail, int *has_seconds, int *has_zone)
{
    size_t i;
    static const char SHAPE[] = "dddd-dd-dd";
    *has_seconds = *has_zone = 0;
    if (avail < 16)
        return 0;
    for (i = 0; i < 10; i++)
        if (SHAPE[i] == 'd' ? !dig(p[i]) : p[i] != '-')
            return 0;
    if (p[10] != 'T' && p[10] != ' ')
        return 0;
    if (!dig(p[11]) || !dig(p[12]) || p[13] != ':' || !dig(p[14]) || !dig(p[15]))
        return 0;
    i = 16;
    if (i + 2 < avail && p[i] == ':' && dig(p[i + 1]) && dig(p[i + 2])) {
        i += 3;
        *has_seconds = 1;
        if (i + 1 < avail && (p[i] == '.' || p[i] == ',') && dig(p[i + 1])) {
            i++;
            while (i < avail && dig(p[i]))
                i++;
        }
    }
    /* zone */
    {
        size_t z = i;
        if (z < avail && p[z] == ' ' && z + 1 < avail && (p[z + 1] == '+' || p[z + 1] == '-'))
            z++;
        if (z < avail && p[z] == 'Z') {
            *has_zone = 1;
            i = z + 1;
        } else if (z + 2 < avail && (p[z] == '+' || p[z] == '-') && dig(p[z + 1]) && dig(p[z + 2])) {
            size_t e = z + 3;
            if (e + 2 < avail && p[e] == ':' && dig(p[e + 1]) && dig(p[e + 2]))
                e += 3;
            else if (e + 1 < avail && dig(p[e]) && dig(p[e + 1]))
                e += 2;
            if (e >= avail || !dig(p[e])) { /* not the start of a longer number */
                *has_zone = 1;
                i = e;
            }
        }
    }
    /* must not run into more digits or letters (e.g. a longer identifier) */
    if (i < avail && (dig(p[i]) || (p[i] >= 'a' && p[i] <= 'z') || (p[i] >= 'A' && p[i] <= 'Z')))
        return 0;
    return i;
}

int cmd_filter(int argc, char **argv)
{
    static const struct option LONG[] = {{"precision", required_argument, NULL, 'p'},
                                         {"assume-utc", no_argument, NULL, 'U'},
                                         {"assume-local", no_argument, NULL, 'L'},
                                         {"help", no_argument, NULL, 'h'},
                                         {NULL, 0, NULL, 0}};
    int precision = -1, assume = 0, c;
    char *line = NULL;
    size_t cap = 0;
    ssize_t len;
    emt_wide_t now = wide_now();

    while ((c = getopt_long(argc, argv, "p:h", LONG, NULL)) != -1) {
        switch (c) {
        case 'p': precision = parse_precision(optarg); break;
        case 'U': assume = 1; break;
        case 'L': assume = 2; break;
        case 'h': fputs(FILTER_USAGE, stdout); return 0;
        default: fputs(FILTER_USAGE, stderr); return EXIT_USAGE;
        }
    }
    if (optind < argc)
        die(EXIT_USAGE, "filter reads stdin and takes no file arguments");

    while ((len = getline(&line, &cap, stdin)) >= 0) {
        size_t i = 0, n = (size_t)len;
        while (i < n) {
            int has_seconds, has_zone;
            size_t m = 0;
            if (dig(line[i]) && (i == 0 || !dig(line[i - 1])))
                m = match_timestamp(line + i, n - i, &has_seconds, &has_zone);
            if (m && m < 100 && (has_zone || assume)) {
                char text[128], err[256], out[EMT_BUFSIZE];
                when_t w;
                memcpy(text, line + i, m);
                text[m] = '\0';
                if (parse_when(text, assume == 2, now, &w, err, sizeof err) == 0 &&
                    emt_format_wide(out, sizeof out, EMT_FORM_STAMP, w.t, precision >= 0 ? precision : has_seconds ? 5 : 3) > 0) {
                    fputs(out, stdout);
                    i += m;
                    continue;
                }
            }
            putchar(line[i++]);
        }
        if (ferror(stdout))
            break;
    }
    free(line);
    if (fflush(stdout) != 0)
        return EXIT_FAIL;
    return 0;
}

/* ------------------------------------------------------------------ is */

static const char IS_USAGE[] =
    "Usage: emt is [-d WHEN] CONDITION...\n"
    "\n"
    "Exit 0 if every CONDITION holds now (or at WHEN), 1 if not. For guards in scripts,\n"
    "cron lines and systemd ExecCondition=:\n"
    "    emt is day=0 && start-the-year\n"
    "\n"
    "Counted from 1, as people say them (SPEC section 3a):\n"
    "  iso-week=N[,N...]  (1-53)    iso-weekday=N[,N...]  (1 = Monday .. 7 = Sunday)\n"
    "  quarter-number=N[,N...] (1-4)    week-of-quarter=N[,N...] (1-13)\n"
    "  moon=N[,N...] (1-13)    day-of-moon=N[,N...] (1-28)\n"
    "  (neither quarter-number nor week-of-quarter matches in the leap week)\n"
    "Counted from 0, as the arithmetic fields are:\n"
    "  day=N[,N...] (0-370)  weekday=N[,N...] (0 = Monday)  week=N[,N...] (0-52)\n"
    "  quarter=N[,N...] (0-3; 4 is the leap week)\n"
    "And: week-year=N[,N...]  leap-week  long-year.  A range is written 364-370.\n";

static int in_list(const char *list, long long v)
{
    const char *p = list;
    while (*p) {
        char *end;
        long long a = strtoll(p, &end, 10), b;
        if (end == p)
            die(EXIT_USAGE, "bad number list '%s'", list);
        b = a;
        if (*end == '-' && dig(end[1])) {
            p = end + 1;
            b = strtoll(p, &end, 10);
        }
        if (v >= a && v <= b)
            return 1;
        if (*end == ',')
            end++;
        else if (*end)
            die(EXIT_USAGE, "bad number list '%s'", list);
        p = end;
    }
    return 0;
}

int cmd_is(int argc, char **argv)
{
    emt_wide_t t = wide_now();
    emt_fields_t f;
    int i = 1, ok = 1;

    if (argc > 1 && (strcmp(argv[1], "--help") == 0 || strcmp(argv[1], "-h") == 0)) {
        fputs(IS_USAGE, stdout);
        return 0;
    }
    if (argc > 2 && strcmp(argv[1], "-d") == 0) {
        char err[512];
        when_t w;
        if (parse_when(argv[2], 0, t, &w, err, sizeof err))
            die(EXIT_USAGE, "%s", err);
        t = w.t;
        i = 3;
    }
    if (i >= argc) {
        fputs(IS_USAGE, stderr);
        return EXIT_USAGE;
    }
    if (emt_fields_from_wide(t, &f))
        die(EXIT_USAGE, "%s", emt_strerror(EMT_ERANGE));
    for (; i < argc; i++) {
        const char *a = argv[i];
        if (strncmp(a, "day=", 4) == 0)
            ok &= in_list(a + 4, f.day);
        else if (strncmp(a, "weekday=", 8) == 0)
            ok &= in_list(a + 8, f.weekday);
        else if (strncmp(a, "week=", 5) == 0)
            ok &= in_list(a + 5, f.week);
        else if (strncmp(a, "quarter=", 8) == 0)
            ok &= in_list(a + 8, f.quarter);
        else if (strncmp(a, "iso-week=", 9) == 0)
            ok &= in_list(a + 9, f.iso_week);
        else if (strncmp(a, "iso-weekday=", 12) == 0)
            ok &= in_list(a + 12, f.iso_weekday);
        else if (strncmp(a, "quarter-number=", 15) == 0)
            ok &= in_list(a + 15, f.quarter_number) && !f.leap_week;
        else if (strncmp(a, "week-of-quarter=", 16) == 0)
            ok &= in_list(a + 16, f.week_of_quarter) && !f.leap_week;
        else if (strncmp(a, "moon=", 5) == 0)
            ok &= in_list(a + 5, f.moon) && !f.leap_week;
        else if (strncmp(a, "day-of-moon=", 12) == 0)
            ok &= in_list(a + 12, f.day_of_moon) && !f.leap_week;
        else if (strncmp(a, "week-year=", 10) == 0)
            ok &= in_list(a + 10, f.week_year);
        else if (strcmp(a, "leap-week") == 0)
            ok &= f.leap_week;
        else if (strcmp(a, "long-year") == 0)
            ok &= f.long_year;
        else {
            fprintf(stderr, "%s: unknown condition '%s'\n%s", progname, a, IS_USAGE);
            return EXIT_USAGE;
        }
    }
    return ok ? 0 : 1;
}

/* ------------------------------------------------------------------ diff */

static const char DIFF_USAGE[] =
    "Usage: emt diff [-p N] [-u UNIT] [-w | --formal] WHEN [WHEN]\n"
    "\n"
    "The duration from the first instant to the second (default: now), as a decimal\n"
    "duration: 7.000d, 2.083cd, 62.500md, 10ud. Negative if the second is earlier.\n"
    "\n"
    "  -u, --unit=UNIT     d (default), dd, cd, md or ud; with -w also auto (the default\n"
    "                      there: the largest unit holding one whole)\n"
    "  -p, --precision=N   fraction digits (default 3; 0 with -w)\n"
    "  -w, --words         in words, everyday names: \"2 centi\", \"1 deci\", \"3 days\"\n"
    "      --formal        in words, formal names: \"2 centidays\", \"1 deciday\"\n";

int cmd_diff(int argc, char **argv)
{
    static const struct option LONG[] = {{"precision", required_argument, NULL, 'p'},
                                         {"unit", required_argument, NULL, 'u'},
                                         {"words", no_argument, NULL, 'w'},
                                         {"formal", no_argument, NULL, 'F'},
                                         {"help", no_argument, NULL, 'h'},
                                         {NULL, 0, NULL, 0}};
    int precision = -1, c, words = -1, unit_given = 0;
    emt_unit unit = EMT_UNIT_DAY;
    emt_wide_t now = wide_now();
    when_t a, b;
    char err[512], out[EMT_BUFSIZE];
    int64_t x, y, d;

    while ((c = getopt_long(argc, argv, "+p:u:wh", LONG, NULL)) != -1) {
        switch (c) {
        case 'p': precision = parse_precision(optarg); break;
        case 'w': words = EMT_DURATION_SHORT; break;
        case 'F': words = EMT_DURATION_FORMAL; break;
        case 'u':
            unit_given = 1;
            if (strcmp(optarg, "d") == 0)
                unit = EMT_UNIT_DAY;
            else if (strcmp(optarg, "dd") == 0)
                unit = EMT_UNIT_DECIDAY;
            else if (strcmp(optarg, "cd") == 0)
                unit = EMT_UNIT_CENTIDAY;
            else if (strcmp(optarg, "md") == 0)
                unit = EMT_UNIT_MILLIDAY;
            else if (strcmp(optarg, "ud") == 0)
                unit = EMT_UNIT_MICRODAY;
            else if (strcmp(optarg, "auto") == 0)
                unit = EMT_UNIT_AUTO;
            else
                die(EXIT_USAGE, "unit must be d, dd, cd, md, ud (or auto with -w)");
            break;
        case 'h': fputs(DIFF_USAGE, stdout); return 0;
        default: fputs(DIFF_USAGE, stderr); return EXIT_USAGE;
        }
    }
    if (argc - optind < 1 || argc - optind > 2) {
        fputs(DIFF_USAGE, stderr);
        return EXIT_USAGE;
    }
    if (parse_when(argv[optind], 0, now, &a, err, sizeof err))
        die(EXIT_USAGE, "%s", err);
    if (parse_when(argc - optind == 2 ? argv[optind + 1] : "now", 0, now, &b, err, sizeof err))
        die(EXIT_USAGE, "%s", err);
    /* through (days, ns) so that instants outside int64 nanoseconds still subtract */
    x = b.t.unix_day - a.t.unix_day;
    y = b.t.ns_of_day - a.t.ns_of_day;
    /* give days and nanoseconds the same sign, so that x * ns-per-day overflows only when the
       whole difference does: the limit is int64 nanoseconds (about 106 751.99 days) */
    if (x < 0 && y > 0) {
        x++;
        y -= EMT_NS_PER_DAY;
    } else if (x > 0 && y < 0) {
        x--;
        y += EMT_NS_PER_DAY;
    }
    if (emt_add_days(y, x, &d) != EMT_OK)
        die(EXIT_FAIL, "the two instants are more than about 292 years apart (beyond 64-bit nanoseconds): %lld days",
            (long long)x);
    if (words >= 0) {
        if (emt_duration_words(out, sizeof out, d, unit_given ? unit : EMT_UNIT_AUTO, (emt_duration_style)words,
                               precision < 0 ? 0 : precision) < 0)
            die(EXIT_FAIL, "cannot format the duration");
    } else {
        if (unit == EMT_UNIT_AUTO)
            die(EXIT_USAGE, "-u auto needs -w or --formal");
        if (emt_format_duration(out, sizeof out, d, unit, precision < 0 ? 3 : precision) < 0)
            die(EXIT_FAIL, "cannot format the duration");
    }
    puts(out);
    return 0;
}

/* ------------------------------------------------------------------ next */

static const char NEXT_USAGE[] =
    "Usage: emt next [-d WHEN] [-n COUNT] [every] ORDINAL WEEKDAY of the quarter\n"
    "\n"
    "The next day (from 00:00 UTC) that is the ORDINAL WEEKDAY of its quarter, strictly\n"
    "after now (or after WHEN), printed as a date stamp and in words:\n"
    "    emt next third Monday of the quarter        2027@014  the 3rd Monday of Q1 2027\n"
    "    emt next -n 4 \"every last Friday of the quarter\"\n"
    "Every quarter is 13 weeks, so such a recurrence falls on the same day numbers every\n"
    "year (the third Monday: days 014, 105, 196, 287).\n"
    "\n"
    "  ORDINAL   first .. thirteenth, 1st .. 13th, or last\n"
    "  WEEKDAY   Monday .. Sunday, capitalised as written\n"
    "  -d, --date=WHEN   start after WHEN instead of now\n"
    "  -n, --count=N     print the next N occurrences (default 1, at most 1000)\n"
    "Only these exact phrasings are understood; free-form English is not.\n";

/* "[every ]ORDINAL WEEKDAY of the quarter" -> n (1..13 or -1), iso_weekday.  0 or -1. */
static int parse_recurrence(const char *s, int *n, int *iso_weekday)
{
    static const char *const ORD[13] = {"first", "second", "third", "fourth", "fifth", "sixth", "seventh",
                                        "eighth", "ninth", "tenth", "eleventh", "twelfth", "thirteenth"};
    size_t k, l;
    *n = 0;
    if (strncmp(s, "every ", 6) == 0)
        s += 6;
    if (strncmp(s, "last ", 5) == 0) {
        *n = -1;
        s += 5;
    } else {
        for (k = 0; k < 13 && !*n; k++) {
            l = strlen(ORD[k]);
            if (strncmp(s, ORD[k], l) == 0 && s[l] == ' ') {
                *n = (int)k + 1;
                s += l + 1;
            }
        }
        if (!*n && dig(s[0])) {
            char want[8];
            int v = s[0] - '0', len = 1;
            if (dig(s[1])) {
                v = v * 10 + (s[1] - '0');
                len = 2;
            }
            if (s[0] == '0' || v < 1 || v > 13 || emt_ordinal(want, sizeof want, v) < 0)
                return -1;
            l = strlen(want);
            if (strncmp(s, want, l) != 0 || s[l] != ' ')
                return -1;
            (void)len;
            *n = v;
            s += l + 1;
        }
    }
    if (!*n)
        return -1;
    for (k = 1; k <= 7; k++) {
        const char *name = emt_weekday_name((int)k);
        l = strlen(name);
        if (strncmp(s, name, l) == 0 && strcmp(s + l, " of the quarter") == 0) {
            *iso_weekday = (int)k;
            return 0;
        }
    }
    return -1;
}

int cmd_next(int argc, char **argv)
{
    static const struct option LONG[] = {{"date", required_argument, NULL, 'd'},
                                         {"count", required_argument, NULL, 'n'},
                                         {"help", no_argument, NULL, 'h'},
                                         {NULL, 0, NULL, 0}};
    emt_wide_t t = wide_now();
    char phrase[256], err[512], stamp[EMT_BUFSIZE], words[EMT_BUFSIZE];
    long count = 1;
    int c, n, wd, i;
    size_t used = 0;

    while ((c = getopt_long(argc, argv, "d:n:h", LONG, NULL)) != -1) {
        switch (c) {
        case 'd': {
            when_t w;
            if (parse_when(optarg, 0, t, &w, err, sizeof err))
                die(EXIT_USAGE, "%s", err);
            t = w.t;
            break;
        }
        case 'n': {
            char *end;
            count = strtol(optarg, &end, 10);
            if (*end || end == optarg || count < 1 || count > 1000)
                die(EXIT_USAGE, "count must be 1..1000");
            break;
        }
        case 'h': fputs(NEXT_USAGE, stdout); return 0;
        default: fputs(NEXT_USAGE, stderr); return EXIT_USAGE;
        }
    }
    if (optind >= argc) {
        fputs(NEXT_USAGE, stderr);
        return EXIT_USAGE;
    }
    /* the phrase may be one quoted argument or several words */
    phrase[0] = '\0';
    for (i = optind; i < argc; i++) {
        size_t l = strlen(argv[i]);
        if (used + l + 2 > sizeof phrase)
            die(EXIT_USAGE, "recurrence too long");
        if (used)
            phrase[used++] = ' ';
        memcpy(phrase + used, argv[i], l + 1);
        used += l;
    }
    if (parse_recurrence(phrase, &n, &wd))
        die(EXIT_USAGE, "'%s' is not a recurrence emt understands.\n"
                        "Expected e.g. 'third Monday of the quarter', 'every 1st Friday of the quarter',\n"
                        "'last Sunday of the quarter' (ordinals first..thirteenth, 1st..13th or last;\n"
                        "the weekday capitalised)", phrase);
    for (; count > 0; count--) {
        int rc = emt_next_quarterly_wide(t, n, wd, &t);
        if (rc)
            die(EXIT_FAIL, "%s", emt_strerror(rc));
        emt_format_wide(stamp, sizeof stamp, EMT_FORM_STAMP, t, 0);
        emt_format_words_wide(words, sizeof words, t, EMT_WORDS_QUARTER);
        printf("%s  %s\n", stamp, words);
    }
    return 0;
}
