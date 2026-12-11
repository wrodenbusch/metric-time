/*
 * emt - Earth Metric Time on the command line, in the spirit of date(1).
 *
 * This file: option parsing, printing and converting instants, and setting the
 * system clock.  Subcommands live in cal.c, sched.c and misc.c.
 */
#include "emtcli.h"

#include <errno.h>
#include <getopt.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#ifdef __linux__
#include <sys/timex.h>
#endif
#ifdef EMT_USE_SETTIMEOFDAY
#include <sys/time.h>
#endif

static const char USAGE[] =
    "Usage: emt [OPTION]... [+TEMPLATE]\n"
    "       emt -s WHEN [--dry-run]\n"
    "       emt COMMAND [ARG]...\n"
    "\n"
    "Print or convert an instant in Earth Metric Time, or set the system clock from it.\n"
    "\n"
    "  -d, --date=WHEN       show WHEN instead of now\n"
    "  -p, --precision=N     fraction digits (default 3; 5 is where a seconds hand would be)\n"
    "  -f, --form=FORM       stamp (default), date, time, clock, short, mjd, restricted, url,\n"
    "                        iso, unix, unix-ns, fields, json, spoken, and the written-out\n"
    "                        forms words-day, words-quarter, words-season, words-year,\n"
    "                        words-week, words-display, words-moon (\"moon 13, day 11, 2026\")\n"
    "      --say             same as --form=spoken: \"five thirty-four E M T\"\n"
    "      --words           same as --form=words-quarter: \"the 11th Thursday of Q4 2026\"\n"
    "  -I, --iso             same as --form=iso: convert to ISO 8601 (UTC)\n"
    "  -l, --local           read zoneless ISO input as local time, and print ISO output\n"
    "                        with the local UTC offset (the default for both is UTC)\n"
    "  -s, --set=WHEN        set the system clock (needs root); a time alone sets today's time\n"
    "  -n, --dry-run         with --set: print exactly what would be set and change nothing\n"
    "  -h, --help            this help\n"
    "  -V, --version         version\n"
    "\n"
    "WHEN is a stamp (2026@346.534), a time alone (534emt), a day count (mjd61384.534),\n"
    "a date in words (\"the 11th Thursday of Q4 2026\", \"2026 day 346\"), ISO 8601 (2026-12-10T12:48:57Z, 2026-12-10, 12:48), a Unix time (unix:1796906937) or 'now',\n"
    "optionally followed by +DURATION or -DURATION (2026@346+7d, +62.5md).\n"
    "\n"
    "TEMPLATE: %S stamp, %E date, %T time alone, %C clock face, %h short stamp, %J day count,\n"
    "  %R restricted, %U URL form, %Y week-year, %D day, %m milliday, %F fraction digits,\n"
    "  %V ISO week (1-53), %i ISO weekday (1 = Monday), %q quarter (1-4), %k week of the\n"
    "  quarter (1-13), %P \"Thursday \xc2\xb7 week 50 \xc2\xb7 Q4\", %A/%a weekday name, %L leap week,\n"
    "  %w %W %Q the 0-based weekday, week and quarter (for arithmetic),\n"
    "  %G days in the week-year, %I ISO 8601, %u Unix seconds, %v spoken, %n %t %%.  A number sets the\n"
    "  precision: %5S, %3I.\n"
    "\n"
    "Commands:\n"
    "  cal [WEEK-YEAR]       the week-year as four 13-week quarters, the leap week apart\n"
    "  watch                 a running clock\n"
    "  explain WHEN          everything about an instant, in words\n"
    "  next RECURRENCE       the next 'third Monday of the quarter' (and the ones after)\n"
    "  at WHEN -- COMMAND    run a command at an instant\n"
    "  timer SCHEDULE        systemd timer units for 'every day at 250emt' and the like\n"
    "  cron SCHEDULE         the same as crontab lines\n"
    "  filter                rewrite ISO 8601 timestamps on stdin as stamps\n"
    "  is CONDITION...       exit 0 if now matches (day=0, weekday=3, leap-week, ...)\n"
    "  diff WHEN WHEN        the duration between two instants\n"
    "  add WHEN DURATION...  an instant plus durations (62.5md, -7d, 10ud)\n"
    "Run 'emt COMMAND --help' for each.  The week-year is the ISO week-numbering year,\n"
    "not the Gregorian year: 1 January 2027 is 2026@368.\n";

enum out_form { OF_STAMP, OF_DATE, OF_TIME, OF_CLOCK, OF_SHORT, OF_MJD, OF_RESTRICTED, OF_URL, OF_ISO, OF_UNIX, OF_UNIX_NS, OF_FIELDS, OF_JSON, OF_SPOKEN,
                    OF_WORDS_DAY, OF_WORDS_QUARTER, OF_WORDS_SEASON, OF_WORDS_YEAR, OF_WORDS_WEEK, OF_WORDS_DISPLAY, OF_WORDS_MOON };

static const struct {
    const char *name;
    enum out_form form;
} FORM_NAMES[] = {{"stamp", OF_STAMP}, {"date", OF_DATE}, {"time", OF_TIME}, {"clock", OF_CLOCK},
                  {"short", OF_SHORT}, {"mjd", OF_MJD}, {"restricted", OF_RESTRICTED}, {"url", OF_URL},
                  {"iso", OF_ISO}, {"unix", OF_UNIX}, {"unix-ns", OF_UNIX_NS}, {"fields", OF_FIELDS},
                  {"json", OF_JSON}, {"spoken", OF_SPOKEN}, {"words-day", OF_WORDS_DAY},
                  {"words-quarter", OF_WORDS_QUARTER}, {"words-season", OF_WORDS_SEASON},
                  {"words-year", OF_WORDS_YEAR}, {"words-week", OF_WORDS_WEEK}, {"words-display", OF_WORDS_DISPLAY}, {"words-moon", OF_WORDS_MOON},
                  {"words", OF_WORDS_QUARTER}};

static int checked(int rc)
{
    if (rc < 0)
        die(rc == EMT_EINVAL ? EXIT_USAGE : EXIT_FAIL, "%s", rc == EMT_EINVAL ? "precision out of range for that form" : emt_strerror(rc));
    return rc;
}

static void print_unix(emt_wide_t t, int digits)
{
    char b[48];
    if (digits > 9)
        die(EXIT_USAGE, "Unix time has at most 9 fraction digits");
    puts(fmt_unix_seconds(b, sizeof b, t, digits));
}

static void print_instant(emt_wide_t t, enum out_form form, int precision, int local)
{
    char b[128];
    emt_fields_t f;
    int64_t ns;
    int has_ns = emt_wide_to_unix_ns(t, &ns) == EMT_OK;

    checked(emt_fields_from_wide(t, &f));
    switch (form) {
    case OF_STAMP: checked(emt_format_wide(b, sizeof b, EMT_FORM_STAMP, t, precision < 0 ? 3 : precision)); break;
    case OF_DATE: checked(emt_format_wide(b, sizeof b, EMT_FORM_STAMP, t, 0)); break;
    case OF_TIME: checked(emt_format_wide(b, sizeof b, EMT_FORM_TIME, t, precision < 0 ? 3 : precision)); break;
    case OF_CLOCK: checked(emt_format_wide(b, sizeof b, EMT_FORM_CLOCK, t, precision < 0 ? 3 : precision)); break;
    case OF_SHORT: checked(emt_format_wide(b, sizeof b, EMT_FORM_SHORT, t, precision < 0 ? 3 : precision)); break;
    case OF_MJD: checked(emt_format_wide(b, sizeof b, EMT_FORM_MJD, t, precision < 0 ? 3 : precision)); break;
    case OF_RESTRICTED: checked(emt_format_wide(b, sizeof b, EMT_FORM_RESTRICTED, t, precision < 0 ? 3 : precision)); break;
    case OF_URL: checked(emt_format_wide(b, sizeof b, EMT_FORM_URL, t, precision < 0 ? 3 : precision)); break;
    case OF_ISO:
        if (local)
            checked(format_iso_local(b, sizeof b, t, precision < 0 ? 0 : precision));
        else
            checked(emt_format_iso8601_wide(b, sizeof b, t, precision < 0 ? 0 : precision));
        break;
    case OF_SPOKEN: checked(emt_spoken(b, sizeof b, (int)(f.ns_of_day / EMT_NS_PER_MILLIDAY))); break;
    case OF_WORDS_DAY: checked(emt_format_words_wide(b, sizeof b, t, EMT_WORDS_DAY)); break;
    case OF_WORDS_QUARTER: checked(emt_format_words_wide(b, sizeof b, t, EMT_WORDS_QUARTER)); break;
    case OF_WORDS_SEASON: checked(emt_format_words_wide(b, sizeof b, t, EMT_WORDS_SEASON)); break;
    case OF_WORDS_YEAR: checked(emt_format_words_wide(b, sizeof b, t, EMT_WORDS_YEAR)); break;
    case OF_WORDS_WEEK: checked(emt_format_words_wide(b, sizeof b, t, EMT_WORDS_WEEK)); break;
    case OF_WORDS_DISPLAY: checked(emt_format_words_wide(b, sizeof b, t, EMT_WORDS_DISPLAY)); break;
    case OF_WORDS_MOON: checked(emt_format_words_wide(b, sizeof b, t, EMT_WORDS_MOON)); break;
    case OF_UNIX:
        print_unix(t, precision < 0 ? 0 : precision);
        return;
    case OF_UNIX_NS:
        if (!has_ns)
            die(EXIT_FAIL, "that instant does not fit in 64-bit nanoseconds (1677..2262)");
        printf("%lld\n", (long long)ns);
        return;
    case OF_FIELDS:
        printf("week_year=%lld\nday=%d\nns_of_day=%lld\nweekday=%d\nweek=%d\nquarter=%d\nleap_week=%d\nlong_year=%d\nmjd_day=%lld\n",
               (long long)f.week_year, f.day, (long long)f.ns_of_day, f.weekday, f.week, f.quarter, f.leap_week,
               f.long_year, (long long)f.mjd_day);
        /* the 1-based display labels; quarter_number and week_of_quarter are empty in the leap week */
        printf("iso_week=%d\niso_weekday=%d\nweekday_name=%s\n", f.iso_week, f.iso_weekday, emt_weekday_name(f.iso_weekday));
        if (f.leap_week)
            printf("quarter_number=\nweek_of_quarter=\n");
        else
            printf("quarter_number=%d\nweek_of_quarter=%d\n", f.quarter_number, f.week_of_quarter);
        if (f.leap_week)
            printf("moon=\nday_of_moon=\n");
        else
            printf("moon=%d\nday_of_moon=%d\n", f.moon, f.day_of_moon);
        return;
    case OF_JSON: {
        char stamp[EMT_BUFSIZE], iso[64];
        checked(emt_format_wide(stamp, sizeof stamp, EMT_FORM_STAMP, t, precision < 0 ? 5 : precision));
        checked(emt_format_iso8601_wide(iso, sizeof iso, t, 9));
        printf("{\"stamp\":\"%s\",\"week_year\":%lld,\"day\":%d,\"ns_of_day\":\"%lld\",\"weekday\":%d,\"week\":%d,"
               "\"quarter\":%d,\"leap_week\":%s,\"long_year\":%s,\"mjd_day\":%lld,",
               stamp, (long long)f.week_year, f.day, (long long)f.ns_of_day, f.weekday, f.week, f.quarter,
               f.leap_week ? "true" : "false", f.long_year ? "true" : "false", (long long)f.mjd_day);
        printf("\"iso_week\":%d,\"iso_weekday\":%d,\"weekday_name\":\"%s\",", f.iso_week, f.iso_weekday,
               emt_weekday_name(f.iso_weekday));
        if (f.leap_week)
            printf("\"quarter_number\":null,\"week_of_quarter\":null,");
        else
            printf("\"quarter_number\":%d,\"week_of_quarter\":%d,", f.quarter_number, f.week_of_quarter);
        if (f.leap_week)
            printf("\"moon\":null,\"day_of_moon\":null,");
        else
            printf("\"moon\":%d,\"day_of_moon\":%d,", f.moon, f.day_of_moon);
        if (has_ns)
            printf("\"unix_ns\":\"%lld\",", (long long)ns);
        else
            printf("\"unix_ns\":null,");
        printf("\"iso8601\":\"%s\"}\n", iso);
        return;
    }
    }
    puts(b);
}

/* ---- setting the clock ---- */

/* 1 if the kernel reports the clock as synchronised (NTP is disciplining it), 0 if not, -1 unknown.
 * adjtimex() with modes = 0 only reads; it changes nothing and needs no privilege. */
static int ntp_synchronised(void)
{
#ifdef __linux__
    struct timex tx;
    memset(&tx, 0, sizeof tx);
    if (adjtimex(&tx) < 0)
        return -1;
    return (tx.status & STA_UNSYNC) ? 0 : 1;
#else
    return -1;
#endif
}

static int do_set(const char *arg, int local, int dry_run)
{
    char err[512], stamp[EMT_BUFSIZE], iso[64], dur_d[EMT_BUFSIZE], secs[48];
    emt_wide_t now = wide_now();
    when_t w;
    int64_t target, now_ns, delta;
    struct timespec ts;
    int ntp, set_rc;

    if (parse_when(arg, local, now, &w, err, sizeof err))
        die(EXIT_USAGE, "%s", err);
    if (emt_wide_to_unix_ns(w.t, &target) != EMT_OK || emt_to_timespec(target, &ts) != EMT_OK)
        die(EXIT_FAIL, "%s: the system clock cannot hold that instant", arg);
    if (target < 0)
        die(EXIT_FAIL, "%s: refusing to set the clock before 1970", arg);
    emt_wide_to_unix_ns(now, &now_ns);
    delta = target - now_ns;

    emt_format_stamp(stamp, sizeof stamp, target, 5);
    emt_format_iso8601(iso, sizeof iso, target, 9);
    emt_format_duration(dur_d, sizeof dur_d, delta, EMT_UNIT_DAY, 5);
    ntp = ntp_synchronised();

    if (dry_run) {
        printf("emt: dry run: would set the system clock (CLOCK_REALTIME) to\n");
        printf("  %s\n", stamp);
        printf("  = %s\n", iso);
#if defined(EMT_USE_SETTIMEOFDAY)
        printf("  = settimeofday({tv_sec = %lld, tv_usec = %ld}, NULL)\n", (long long)ts.tv_sec, (long)(ts.tv_nsec / 1000));
#else
        printf("  = clock_settime(CLOCK_REALTIME, {tv_sec = %lld, tv_nsec = %ld})\n", (long long)ts.tv_sec, (long)ts.tv_nsec);
#endif
        printf("  a step of %s%s (%s) from the present reading\n", delta > 0 ? "+" : "", dur_d, fmt_seconds(secs, sizeof secs, delta));
        if (w.day_implied)
            printf("  (a time alone was given: the day stays today, UTC)\n");
        if (ntp == 1)
            printf("  note: the kernel reports the clock as NTP-synchronised; a time service would undo the step.\n"
                   "        Stop it first: timedatectl set-ntp false\n");
#ifdef __APPLE__
        printf("  note: if \"Set time and date automatically\" is on, timed will undo the step.\n"
               "        Turn it off first: sudo systemsetup -setusingnetworktime off\n");
#endif
        printf("emt: dry run: nothing was changed\n");
        return 0;
    }

#if defined(EMT_USE_SETTIMEOFDAY)
    {
        /* For systems without clock_settime (macOS before 10.12): microsecond resolution. */
        struct timeval tv;
        tv.tv_sec = ts.tv_sec;
        tv.tv_usec = (int)(ts.tv_nsec / 1000);
        set_rc = settimeofday(&tv, NULL);
    }
#else
    set_rc = clock_settime(CLOCK_REALTIME, &ts);
#endif
    if (set_rc != 0) {
        int e = errno;
        fprintf(stderr, "%s: cannot set the system clock: %s\n", progname, strerror(e));
        if (e == EPERM)
            fprintf(stderr,
                    "%s: setting the clock needs root (CAP_SYS_TIME). Nothing was changed.\n"
                    "%s: try 'emt --set %s --dry-run' to see what would be set.\n",
                    progname, progname, arg);
        return EXIT_FAIL;
    }
    printf("%s\n", stamp);
    fprintf(stderr, "%s: system clock stepped by %s%s\n", progname, delta > 0 ? "+" : "", dur_d);
    if (ntp == 1)
        fprintf(stderr,
                "%s: warning: NTP synchronisation is active and will pull the clock back.\n"
                "%s: to keep this setting: timedatectl set-ntp false\n",
                progname, progname);
#ifdef __APPLE__
    fprintf(stderr, "%s: if \"Set time and date automatically\" is on, timed will undo this (systemsetup -setusingnetworktime off)\n", progname);
#else
    fprintf(stderr, "%s: the hardware clock was not touched; to keep the setting across a reboot: hwclock --systohc\n", progname);
#endif
    return 0;
}

/* ---- add ---- */

static enum out_form form_by_name(const char *name)
{
    size_t i;
    for (i = 0; i < sizeof FORM_NAMES / sizeof *FORM_NAMES; i++)
        if (strcmp(name, FORM_NAMES[i].name) == 0)
            return FORM_NAMES[i].form;
    die(EXIT_USAGE, "unknown form '%s' (try --help)", name);
}

static int parse_precision_arg(const char *arg)
{
    char *end;
    long v = strtol(arg, &end, 10);
    if (*end || end == arg || v < 0 || v > 18)
        die(EXIT_USAGE, "precision must be 0..18");
    return (int)v;
}

static const char ADD_USAGE[] =
    "Usage: emt add [-p N] [-f FORM] WHEN DURATION...\n"
    "\n"
    "Add durations to an instant and print the result. A duration is decimal days (d),\n"
    "decidays (dd), centidays (cd), millidays (md) or microdays (ud), or the same in words,\n"
    "and may be negative:\n"
    "    emt add 2026@346.534 62.5md          2026@346.596\n"
    "    emt add now 7d -500md 2cd\n"
    "    emt add now \"2 centi\" \"1 deciday\"    (one argument each, so quote them)\n"
    "There is no year-length unit; for \"the same day next week-year\" see SPEC section 2.\n"
    "\n"
    "  -p, --precision=N   fraction digits of the result (default: 3)\n"
    "  -f, --form=FORM     as for 'emt'\n"
    "Put -- before a WHEN or DURATION that starts with a minus sign.\n"
    "One duration is limited to what 64-bit nanoseconds hold (about 106 751 days).\n";

int cmd_add(int argc, char **argv)
{
    static const struct option LONG[] = {{"precision", required_argument, NULL, 'p'},
                                         {"form", required_argument, NULL, 'f'},
                                         {"help", no_argument, NULL, 'h'},
                                         {NULL, 0, NULL, 0}};
    enum out_form form = OF_STAMP;
    int precision = -1, c;
    emt_wide_t now = wide_now();
    char err[512];
    when_t w;

    while ((c = getopt_long(argc, argv, "+p:f:h", LONG, NULL)) != -1) {
        switch (c) {
        case 'p': precision = parse_precision_arg(optarg); break;
        case 'f': form = form_by_name(optarg); break;
        case 'h': fputs(ADD_USAGE, stdout); return 0;
        default: fputs(ADD_USAGE, stderr); return EXIT_USAGE;
        }
    }
    if (argc - optind < 2) {
        fputs(ADD_USAGE, stderr);
        return EXIT_USAGE;
    }
    if (parse_when(argv[optind], 0, now, &w, err, sizeof err))
        die(EXIT_USAGE, "%s", err);
    for (optind++; optind < argc; optind++) {
        int64_t d;
        int rc;
        if (strcmp(argv[optind], "--") == 0)
            continue; /* lets a negative duration follow: emt add WHEN -- -500md */
        rc = emt_parse_duration(argv[optind], &d);
        if (rc == EMT_ESYNTAX)
            rc = emt_parse_duration_words(argv[optind], &d);
        if (rc == EMT_ESYNTAX)
            die(EXIT_USAGE, "'%s' is not a duration (expected e.g. 62.5md, 2cd, -7d, 10ud, \"2 centi\")", argv[optind]);
        if (rc != EMT_OK || emt_wide_add_ns(w.t, d, &w.t) != EMT_OK)
            die(EXIT_FAIL, "'%s': %s", argv[optind], emt_strerror(EMT_ERANGE));
    }
    print_instant(w.t, form, precision, 0);
    return 0;
}

/* ---- main ---- */

static const struct {
    const char *name;
    int (*fn)(int, char **);
} COMMANDS[] = {{"cal", cmd_cal}, {"watch", cmd_watch}, {"explain", cmd_explain}, {"next", cmd_next}, {"at", cmd_at},
                {"timer", cmd_timer}, {"cron", cmd_cron}, {"filter", cmd_filter}, {"is", cmd_is},
                {"diff", cmd_diff}, {"add", cmd_add}};

int main(int argc, char **argv)
{
    static const struct option LONG[] = {
        {"date", required_argument, NULL, 'd'},  {"precision", required_argument, NULL, 'p'},
        {"form", required_argument, NULL, 'f'},  {"iso", no_argument, NULL, 'I'},
        {"local", no_argument, NULL, 'l'},       {"set", required_argument, NULL, 's'},
        {"dry-run", no_argument, NULL, 'n'},     {"help", no_argument, NULL, 'h'},
        {"version", no_argument, NULL, 'V'},     {"say", no_argument, NULL, 'Y'},
        {"words", no_argument, NULL, 'W'},
        {NULL, 0, NULL, 0}};
    const char *date_arg = NULL, *set_arg = NULL, *tmpl = NULL;
    enum out_form form = OF_STAMP;
    int precision = -1, local = 0, dry_run = 0, c;
    size_t i;
    emt_wide_t now, t;

    if (argc > 1)
        for (i = 0; i < sizeof COMMANDS / sizeof *COMMANDS; i++)
            if (strcmp(argv[1], COMMANDS[i].name) == 0)
                return COMMANDS[i].fn(argc - 1, argv + 1);

    while ((c = getopt_long(argc, argv, "d:p:f:Ils:nhVu", LONG, NULL)) != -1) {
        switch (c) {
        case 'd': date_arg = optarg; break;
        case 'p': {
            char *end;
            long v = strtol(optarg, &end, 10);
            if (*end || end == optarg || v < 0 || v > 18)
                die(EXIT_USAGE, "precision must be 0..18");
            precision = (int)v;
            break;
        }
        case 'f':
            for (i = 0; i < sizeof FORM_NAMES / sizeof *FORM_NAMES; i++)
                if (strcmp(optarg, FORM_NAMES[i].name) == 0) {
                    form = FORM_NAMES[i].form;
                    break;
                }
            if (i == sizeof FORM_NAMES / sizeof *FORM_NAMES)
                die(EXIT_USAGE, "unknown form '%s' (try --help)", optarg);
            break;
        case 'I': form = OF_ISO; break;
        case 'Y': form = OF_SPOKEN; break;
        case 'W': form = OF_WORDS_QUARTER; break;
        case 'l': local = 1; break;
        case 's': set_arg = optarg; break;
        case 'n': dry_run = 1; break;
        case 'u': break; /* accepted for date(1) habit: Earth Metric Time is always UTC-based */
        case 'h': fputs(USAGE, stdout); return 0;
        case 'V': printf("emt %s (libemt %s, specification %s)\n", EMT_VERSION_STRING, EMT_VERSION_STRING, EMT_SPEC_VERSION); return 0;
        default: fprintf(stderr, "Try '%s --help'.\n", progname); return EXIT_USAGE;
        }
    }
    for (; optind < argc; optind++) {
        if (argv[optind][0] == '+' && !tmpl)
            tmpl = argv[optind] + 1;
        else
            die(EXIT_USAGE, "unexpected argument '%s' (a template starts with '+'; to convert use -d WHEN)", argv[optind]);
    }

    if (set_arg) {
        if (date_arg || tmpl)
            die(EXIT_USAGE, "--set cannot be combined with --date or a template");
        return do_set(set_arg, local, dry_run);
    }
    if (dry_run)
        die(EXIT_USAGE, "--dry-run only makes sense with --set");

    now = wide_now();
    t = now;
    if (date_arg) {
        char err[512];
        when_t w;
        if (parse_when(date_arg, local, now, &w, err, sizeof err))
            die(EXIT_USAGE, "%s", err);
        t = w.t;
    }
    if (tmpl) {
        char out[4096];
        int rc = emt_format_template_wide(out, sizeof out, tmpl, t);
        if (rc == EMT_ESYNTAX)
            die(EXIT_USAGE, "unknown directive in template '+%s' (try --help)", tmpl);
        if (rc == EMT_EINVAL)
            die(EXIT_USAGE, "precision out of range in template '+%s'", tmpl);
        checked(rc);
        puts(out);
        return 0;
    }
    print_instant(t, form, precision, local);
    return 0;
}
