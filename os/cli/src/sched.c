/* emt at / emt timer / emt cron: scheduling on Earth Metric Time. */
#include "emtcli.h"

#include <errno.h>
#include <getopt.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

/* ------------------------------------------------------------------ schedules */

enum sched_kind { S_DAILY, S_WEEKLY, S_EVERY, S_YEARDAY, S_QUARTERDAY };

typedef struct {
    enum sched_kind kind;
    int n;          /* weekday (0 = Monday), day of week-year, or day of quarter */
    int64_t tod;    /* nanoseconds of day */
    int64_t period; /* S_EVERY */
    char text[160]; /* the schedule in words */
} sched_t;

static const char SCHEDULE_HELP[] =
    "SCHEDULE is one of:\n"
    "  every day at 250emt\n"
    "  every week on day 3 at 500emt        (day 0 = Monday ... 6 = Sunday)\n"
    "  every 100md                          (a duration that divides the day evenly)\n"
    "  day 0 of every week-year at 000emt   (day 0..370; 364..370 only exist in long years)\n"
    "  day 0 of every quarter at 000emt     (day 0..90)\n"
    "'at TIME' may be left out (000emt). TIME may also be HH:MM[:SS] UTC.\n";

static int to_int(const char *s, int lo, int hi, int *out)
{
    char *end;
    long v = strtol(s, &end, 10);
    if (*end || end == s || v < lo || v > hi)
        return -1;
    *out = (int)v;
    return 0;
}

static int eq(const char *a, const char *b) { return strcmp(a, b) == 0; }

/* words[0..n) -> schedule.  Dies with a usage error on anything else. */
static void parse_schedule(char **words, int n, sched_t *s)
{
    char err[256], tod[EMT_BUFSIZE];
    int i = 0;

    memset(s, 0, sizeof *s);
    if (n >= 2 && eq(words[0], "every") && eq(words[1], "day")) {
        s->kind = S_DAILY;
        i = 2;
    } else if (n >= 1 && eq(words[0], "daily")) {
        s->kind = S_DAILY;
        i = 1;
    } else if (n >= 5 && eq(words[0], "every") && eq(words[1], "week") && eq(words[2], "on") &&
               (eq(words[3], "day") || eq(words[3], "weekday"))) {
        s->kind = S_WEEKLY;
        if (to_int(words[4], 0, 6, &s->n))
            die(EXIT_USAGE, "weekday must be 0..6 (0 = Monday), not '%s'", words[4]);
        i = 5;
    } else if (n >= 2 && eq(words[0], "every") && emt_parse_duration(words[1], &s->period) == EMT_OK) {
        s->kind = S_EVERY;
        if (s->period < EMT_NS_PER_MICRODAY * 10 || EMT_NS_PER_DAY % s->period != 0)
            die(EXIT_USAGE, "'every %s': the period must divide the day evenly and be at least 10ud (e.g. 100md, 125md, 62.5md)", words[1]);
        if (EMT_NS_PER_DAY / s->period > 1000)
            die(EXIT_USAGE, "'every %s' is more than 1000 firings a day; use a loop in the job instead", words[1]);
        i = 2;
    } else if (n >= 5 && eq(words[0], "day") && eq(words[2], "of") && eq(words[3], "every") &&
               (eq(words[4], "week-year") || eq(words[4], "quarter") || eq(words[4], "week"))) {
        if (eq(words[4], "week-year")) {
            s->kind = S_YEARDAY;
            if (to_int(words[1], 0, 370, &s->n))
                die(EXIT_USAGE, "a day of the week-year is 0..370, not '%s'", words[1]);
        } else if (eq(words[4], "quarter")) {
            s->kind = S_QUARTERDAY;
            if (to_int(words[1], 0, 90, &s->n))
                die(EXIT_USAGE, "a day of the quarter is 0..90, not '%s'", words[1]);
        } else {
            s->kind = S_WEEKLY;
            if (to_int(words[1], 0, 6, &s->n))
                die(EXIT_USAGE, "weekday must be 0..6 (0 = Monday), not '%s'", words[1]);
        }
        i = 5;
    } else {
        fprintf(stderr, "%s: cannot understand the schedule.\n%s", progname, SCHEDULE_HELP);
        exit(EXIT_USAGE);
    }
    if (i < n) {
        if (s->kind == S_EVERY || !eq(words[i], "at") || i + 2 != n) {
            fprintf(stderr, "%s: unexpected '%s' in the schedule.\n%s", progname, words[i], SCHEDULE_HELP);
            exit(EXIT_USAGE);
        }
        if (parse_time_of_day(words[i + 1], &s->tod, err, sizeof err))
            die(EXIT_USAGE, "%s", err);
    }
    exact_time(tod, sizeof tod, s->tod);
    switch (s->kind) {
    case S_DAILY: snprintf(s->text, sizeof s->text, "every day at %s", tod); break;
    case S_WEEKLY: snprintf(s->text, sizeof s->text, "every week on day %d at %s", s->n, tod); break;
    case S_EVERY: snprintf(s->text, sizeof s->text, "every %s", words[1]); break;
    case S_YEARDAY: snprintf(s->text, sizeof s->text, "day %d of every week-year at %s", s->n, tod); break;
    case S_QUARTERDAY: snprintf(s->text, sizeof s->text, "day %d of every quarter at %s", s->n, tod); break;
    }
}

/* Split the non-option arguments into schedule words (lower-level words may arrive
 * as one quoted argument: 'every day at 250emt'). */
static int split_words(int argc, char **argv, char *store, size_t storesz, char **words, int maxwords)
{
    int n = 0, a;
    size_t used = 0;
    for (a = 0; a < argc; a++) {
        const char *p = argv[a];
        while (*p) {
            size_t len;
            while (*p == ' ')
                p++;
            if (!*p)
                break;
            len = strcspn(p, " ");
            if (n == maxwords || used + len + 1 > storesz)
                die(EXIT_USAGE, "schedule too long");
            memcpy(store + used, p, len);
            store[used + len] = '\0';
            words[n++] = store + used;
            used += len + 1;
            p += len;
        }
    }
    return n;
}

static const char *const DOW3[7] = {"Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"};

/* "HH:MM:SS[.ffffff]" in UTC.  A time between microseconds is moved to the NEXT
 * microsecond: a timer may fire late, never early. */
static void utc_clock(int64_t tod, char *buf, size_t size)
{
    int64_t us = (tod + 999) / 1000, sec;
    if (us >= INT64_C(86400000000))
        us = INT64_C(86399999999);
    sec = us / 1000000;
    if (us % 1000000) {
        char frac[8];
        int k = 6;
        snprintf(frac, sizeof frac, "%06lld", (long long)(us % 1000000));
        while (k > 0 && frac[k - 1] == '0')
            frac[--k] = '\0';
        snprintf(buf, size, "%02lld:%02lld:%02lld.%s", (long long)(sec / 3600), (long long)(sec / 60 % 60), (long long)(sec % 60), frac);
    } else {
        snprintf(buf, size, "%02lld:%02lld:%02lld", (long long)(sec / 3600), (long long)(sec / 60 % 60), (long long)(sec % 60));
    }
}

/* The calendar dates on which day `d` of a week-year can fall, over the whole 400-year
 * Gregorian cycle, and whether "that weekday AND one of those dates" picks out ONLY that
 * day.  If it does, a compact OnCalendar pattern is exact for ever. */
static int yearday_pattern(int d, unsigned char dates[13][32])
{
    int64_t wy, start, day;
    int m, md, wd = d % 7;
    emt_wide_t t;
    emt_fields_t f;

    memset(dates, 0, 13 * 32);
    for (wy = 2000; wy < 2400; wy++) {
        if (d >= emt_year_length(wy))
            continue;
        emt_year_start(wy, &start);
        emt_civil_from_unix_day(start + d, NULL, &m, &md);
        dates[m][md] = 1;
    }
    emt_year_start(2000, &start);
    t.ns_of_day = 0;
    for (day = start; day < start + 146097; day++) {
        emt_civil_from_unix_day(day, NULL, &m, &md);
        if (!dates[m][md])
            continue;
        t.unix_day = day;
        emt_fields_from_wide(t, &f);
        if (f.weekday == wd && f.day != d)
            return 0; /* the pattern would also fire on some other day */
    }
    return 1;
}

typedef void (*line_fn)(const char *spec, void *ctx);

/* Emit systemd calendar expressions for one day-of-week-year. */
static void emit_yearday(int d, const char *clock, int years, line_fn emit, void *ctx, int *explicit_used)
{
    unsigned char dates[13][32];
    char spec[128];
    int m, md;

    if (yearday_pattern(d, dates)) {
        for (m = 1; m <= 12; m++) {
            for (md = 1; md <= 31; md++) {
                int end = md;
                if (!dates[m][md])
                    continue;
                while (end < 31 && dates[m][end + 1])
                    end++;
                if (end > md)
                    snprintf(spec, sizeof spec, "%s *-%02d-%02d..%02d %s UTC", DOW3[d % 7], m, md, end, clock);
                else
                    snprintf(spec, sizeof spec, "%s *-%02d-%02d %s UTC", DOW3[d % 7], m, md, clock);
                emit(spec, ctx);
                md = end;
            }
        }
    } else {
        /* No pattern is exact; list the actual dates. */
        emt_wide_t today = wide_now();
        emt_fields_t now;
        int64_t wy, start, gy;
        int n = 0;
        emt_fields_from_wide(today, &now);
        *explicit_used = 1;
        for (wy = now.week_year; n < years && wy <= EMT_WEEK_YEAR_MAX; wy++) {
            if (d >= emt_year_length(wy))
                continue;
            emt_year_start(wy, &start);
            if (start + d < today.unix_day)
                continue; /* already past: systemd would never fire it */
            emt_civil_from_unix_day(start + d, &gy, &m, &md);
            snprintf(spec, sizeof spec, "%s %04lld-%02d-%02d %s UTC", DOW3[d % 7], (long long)gy, m, md, clock);
            emit(spec, ctx);
            n++;
        }
    }
}

static void emit_calendar(const sched_t *s, int years, line_fn emit, void *ctx, int *explicit_used)
{
    char clock[32], spec[128];
    int64_t t;
    int q;

    *explicit_used = 0;
    utc_clock(s->tod, clock, sizeof clock);
    switch (s->kind) {
    case S_DAILY:
        snprintf(spec, sizeof spec, "*-*-* %s UTC", clock);
        emit(spec, ctx);
        break;
    case S_WEEKLY:
        snprintf(spec, sizeof spec, "%s *-*-* %s UTC", DOW3[s->n], clock);
        emit(spec, ctx);
        break;
    case S_EVERY:
        for (t = 0; t < EMT_NS_PER_DAY; t += s->period) {
            utc_clock(t, clock, sizeof clock);
            snprintf(spec, sizeof spec, "*-*-* %s UTC", clock);
            emit(spec, ctx);
        }
        break;
    case S_YEARDAY:
        emit_yearday(s->n, clock, years, emit, ctx, explicit_used);
        break;
    case S_QUARTERDAY:
        for (q = 0; q < 4; q++)
            emit_yearday(q * 91 + s->n, clock, years, emit, ctx, explicit_used);
        break;
    }
}

/* ------------------------------------------------------------------ emt timer */

static const char TIMER_USAGE[] =
    "Usage: emt timer [OPTION]... SCHEDULE [-- COMMAND [ARG]...]\n"
    "\n"
    "Write a systemd timer (and service) that fires on an Earth Metric Time schedule.\n"
    "systemd has no notion of EMT, so the schedule is translated to OnCalendar= lines\n"
    "in UTC, which is exact: EMT is a fixed function of UTC and has no time zones.\n"
    "\n"
    "  -N, --name=NAME       unit name (default emt-job): NAME.timer and NAME.service\n"
    "  -o, --output=DIR      write the two unit files into DIR instead of printing them\n"
    "      --oncalendar      print only the calendar expressions, one per line\n"
    "                        (each is accepted by 'systemd-analyze calendar' and by\n"
    "                        'systemd-run --on-calendar=')\n"
    "      --years=N         when a schedule needs explicit dates, list N of them (default 30)\n"
    "  COMMAND               what the service runs (an absolute path, as systemd requires)\n"
    "\n";

struct unit_out {
    FILE *fp;
    int count;
};

static void emit_unit_line(const char *spec, void *ctx)
{
    struct unit_out *u = (struct unit_out *)ctx;
    fprintf(u->fp, "OnCalendar=%s\n", spec);
    u->count++;
}

static void emit_plain_line(const char *spec, void *ctx)
{
    struct unit_out *u = (struct unit_out *)ctx;
    fprintf(u->fp, "%s\n", spec);
    u->count++;
}

/* systemd's ExecStart= quoting: double quotes, with \ and " escaped; % doubled. */
static void put_systemd_arg(FILE *fp, const char *s)
{
    const char *p;
    int plain = *s != '\0';
    for (p = s; *p; p++)
        if (*p == ' ' || *p == '\t' || *p == '"' || *p == '\'' || *p == '\\' || *p == ';' || *p == '%' || *p == '$')
            plain = 0;
    if (plain) {
        fputs(s, fp);
        return;
    }
    fputc('"', fp);
    for (p = s; *p; p++) {
        if (*p == '"' || *p == '\\')
            fputc('\\', fp);
        if (*p == '%' || *p == '$')
            fputc(*p, fp); /* %% and $$ are the literal characters */
        fputc(*p, fp);
    }
    fputc('"', fp);
}

int cmd_timer(int argc, char **argv)
{
    static const struct option LONG[] = {{"name", required_argument, NULL, 'N'},
                                         {"output", required_argument, NULL, 'o'},
                                         {"oncalendar", no_argument, NULL, 'C'},
                                         {"years", required_argument, NULL, 'y'},
                                         {"help", no_argument, NULL, 'h'},
                                         {NULL, 0, NULL, 0}};
    const char *name = "emt-job", *outdir = NULL;
    int only_calendar = 0, years = 30, c, nwords, ncmd = 0, explicit_used = 0, i, split = -1;
    char store[512], *words[24], path[1024];
    char **cmd = NULL;
    sched_t s;
    struct unit_out u;
    FILE *fp = stdout;

    while ((c = getopt_long(argc, argv, "+N:o:h", LONG, NULL)) != -1) {
        switch (c) {
        case 'N': name = optarg; break;
        case 'o': outdir = optarg; break;
        case 'C': only_calendar = 1; break;
        case 'y':
            if (to_int(optarg, 1, 1000, &years))
                die(EXIT_USAGE, "--years must be 1..1000");
            break;
        case 'h':
            fputs(TIMER_USAGE, stdout);
            fputs(SCHEDULE_HELP, stdout);
            return 0;
        default: fputs(TIMER_USAGE, stderr); return EXIT_USAGE;
        }
    }
    for (i = optind; i < argc; i++)
        if (eq(argv[i], "--")) {
            split = i;
            break;
        }
    /* getopt consumes a leading "--"; a command after the schedule keeps its own */
    if (split >= 0) {
        cmd = argv + split + 1;
        ncmd = argc - split - 1;
        argc = split;
    }
    if (strchr(name, '/') || !*name)
        die(EXIT_USAGE, "bad unit name '%s'", name);
    nwords = split_words(argc - optind, argv + optind, store, sizeof store, words, 24);
    if (nwords == 0) {
        fputs(TIMER_USAGE, stderr);
        fputs(SCHEDULE_HELP, stderr);
        return EXIT_USAGE;
    }
    parse_schedule(words, nwords, &s);

    if (only_calendar) {
        u.fp = stdout;
        u.count = 0;
        emit_calendar(&s, years, emit_plain_line, &u, &explicit_used);
        return 0;
    }

    if (outdir) {
        snprintf(path, sizeof path, "%s/%s.timer", outdir, name);
        fp = fopen(path, "w");
        if (!fp)
            die(EXIT_FAIL, "%s: %s", path, strerror(errno));
    } else {
        printf("# ---- %s.timer ----\n", name);
    }
    fprintf(fp, "# Generated by: emt timer. Earth Metric Time schedule: %s\n", s.text);
    fprintf(fp, "# Times are UTC; Earth Metric Time has no time zones, so this never shifts.\n");
    fprintf(fp, "[Unit]\nDescription=EMT schedule: %s\n\n[Timer]\n", s.text);
    u.fp = fp;
    u.count = 0;
    emit_calendar(&s, years, emit_unit_line, &u, &explicit_used);
    if (explicit_used)
        fprintf(fp, "# No calendar pattern matches exactly this day of the week-year, so the dates are\n"
                    "# listed one by one. REGENERATE this unit before the last date above.\n");
    fprintf(fp, "AccuracySec=1us\nPersistent=false\nUnit=%s.service\n\n[Install]\nWantedBy=timers.target\n", name);
    if (outdir)
        fclose(fp);

    if (outdir) {
        snprintf(path, sizeof path, "%s/%s.service", outdir, name);
        fp = fopen(path, "w");
        if (!fp)
            die(EXIT_FAIL, "%s: %s", path, strerror(errno));
    } else {
        printf("\n# ---- %s.service ----\n", name);
    }
    fprintf(fp, "# Generated by: emt timer. Runs on the schedule in %s.timer\n", name);
    fprintf(fp, "[Unit]\nDescription=EMT job: %s\n\n[Service]\nType=oneshot\nExecStart=", s.text);
    if (ncmd == 0) {
        fprintf(fp, "/bin/true\n# ^ replace with your command (an absolute path)\n");
    } else {
        for (i = 0; i < ncmd; i++) {
            if (i)
                fputc(' ', fp);
            put_systemd_arg(fp, cmd[i]);
        }
        fputc('\n', fp);
        if (cmd[0][0] != '/')
            warnx_("warning: systemd wants an absolute path in ExecStart=, and '%s' is not one", cmd[0]);
    }
    if (outdir) {
        fclose(fp);
        fprintf(stderr, "%s: wrote %s/%s.timer and %s/%s.service\n", progname, outdir, name, outdir, name);
    } else {
        printf("\n# Install for your own user (no root needed):\n"
               "#   emt timer -N %s -o ~/.config/systemd/user ... && systemctl --user daemon-reload\n"
               "#   systemctl --user enable --now %s.timer\n"
               "# Check what systemd understood:  systemctl --user list-timers %s.timer\n",
               name, name, name);
    }
    return 0;
}

/* ------------------------------------------------------------------ emt cron */

static const char CRON_USAGE[] =
    "Usage: emt cron SCHEDULE -- COMMAND [ARG]...\n"
    "\n"
    "Print crontab lines that run COMMAND on an Earth Metric Time schedule.\n"
    "cron has one-minute resolution, a local time zone and no notion of week-years, so:\n"
    "  - the lines start with CRON_TZ=UTC. cronie honours it. Debian and Ubuntu's cron\n"
    "    (vixie-cron) ignores it and reads the hour as local time: there, run the machine\n"
    "    in UTC or use 'emt timer' instead (both facts are tested: make cron-test);\n"
    "  - a time that is not on a whole minute is reached by starting at the minute before\n"
    "    and letting 'emt at --wait' sleep the rest;\n"
    "  - 'day N of every week-year/quarter' runs weekly and is guarded by 'emt is day=N'.\n"
    "\n";

static void put_cron_command(char **cmd, int ncmd)
{
    int i;
    char buf[2048];
    for (i = 0; i < ncmd; i++) {
        /* quote for the shell, then escape % (cron turns a bare % into a newline) */
        FILE *mem;
        const char *p;
        size_t n;
        mem = tmpfile();
        if (!mem)
            die(EXIT_FAIL, "tmpfile: %s", strerror(errno));
        put_shell_quoted(mem, cmd[i]);
        rewind(mem);
        n = fread(buf, 1, sizeof buf - 1, mem);
        buf[n] = '\0';
        fclose(mem);
        if (i)
            putchar(' ');
        for (p = buf; *p; p++) {
            if (*p == '%')
                putchar('\\');
            putchar(*p);
        }
    }
}

static void cron_line(const sched_t *s, int64_t tod, int dow_emt, const char *guard, char **cmd, int ncmd)
{
    int64_t minute_start = tod / INT64_C(60000000000);
    char t[EMT_BUFSIZE];
    printf("%lld %lld * * ", (long long)(minute_start % 60), (long long)(minute_start / 60));
    if (dow_emt >= 0)
        printf("%d ", (dow_emt + 1) % 7); /* cron: 0 = Sunday; EMT: 0 = Monday */
    else
        printf("* ");
    if (guard)
        printf("emt is %s && ", guard);
    if (tod % INT64_C(60000000000)) {
        /* --grace covers cron starting us a moment late */
        printf("emt at --wait --grace 0.5md %s -- ", exact_time(t, sizeof t, tod));
    }
    put_cron_command(cmd, ncmd);
    putchar('\n');
    (void)s;
}

int cmd_cron(int argc, char **argv)
{
    char store[512], *words[24], guard[64], tod[EMT_BUFSIZE];
    int nwords, ncmd = 0, i, split = -1;
    char **cmd = NULL;
    sched_t s;
    int64_t t;

    if (argc > 1 && (eq(argv[1], "--help") || eq(argv[1], "-h"))) {
        fputs(CRON_USAGE, stdout);
        fputs(SCHEDULE_HELP, stdout);
        return 0;
    }
    for (i = 1; i < argc; i++)
        if (eq(argv[i], "--")) {
            split = i;
            break;
        }
    if (split < 0 || split + 1 >= argc) {
        fputs(CRON_USAGE, stderr);
        fputs(SCHEDULE_HELP, stderr);
        return EXIT_USAGE;
    }
    cmd = argv + split + 1;
    ncmd = argc - split - 1;
    nwords = split_words(split - 1, argv + 1, store, sizeof store, words, 24);
    if (nwords == 0) {
        fputs(CRON_USAGE, stderr);
        return EXIT_USAGE;
    }
    parse_schedule(words, nwords, &s);

    emt_format_time_of_day(tod, sizeof tod, s.tod, 3);
    printf("# Earth Metric Time schedule: %s\n", s.text);
    printf("# Generated by: emt cron. Times below are UTC; EMT has no time zones.\n");
    printf("CRON_TZ=UTC\n");
    switch (s.kind) {
    case S_DAILY: cron_line(&s, s.tod, -1, NULL, cmd, ncmd); break;
    case S_WEEKLY: cron_line(&s, s.tod, s.n, NULL, cmd, ncmd); break;
    case S_EVERY:
        for (t = 0; t < EMT_NS_PER_DAY; t += s.period)
            cron_line(&s, t, -1, NULL, cmd, ncmd);
        break;
    case S_YEARDAY:
        snprintf(guard, sizeof guard, "day=%d", s.n);
        cron_line(&s, s.tod, s.n % 7, guard, cmd, ncmd);
        break;
    case S_QUARTERDAY:
        snprintf(guard, sizeof guard, "day=%d,%d,%d,%d", s.n, s.n + 91, s.n + 182, s.n + 273);
        cron_line(&s, s.tod, s.n % 7, guard, cmd, ncmd);
        break;
    }
    return 0;
}

/* ------------------------------------------------------------------ emt at */

static const char AT_USAGE[] =
    "Usage: emt at [OPTION]... WHEN [--] COMMAND [ARG]...\n"
    "\n"
    "Run COMMAND once, at an Earth Metric Time instant.\n"
    "\n"
    "WHEN: a stamp (2026@346.534), a time alone (534emt: its next occurrence, today or\n"
    "tomorrow), +DURATION from now (+50md), or anything else 'emt -d' accepts.\n"
    "\n"
    "  -w, --wait          stay in the foreground: sleep until WHEN, then run COMMAND\n"
    "      --systemd       hand the job to 'systemd-run --user --on-calendar' (the default\n"
    "                      when systemd-run exists)\n"
    "      --atd           hand the job to at(1); at(1) only knows minutes, so the job itself\n"
    "                      waits out the remainder with 'emt at --wait'\n"
    "  -P, --print         only print the commands that would schedule the job\n"
    "  -g, --grace=DUR     if a time alone passed less than DUR ago, run now instead of\n"
    "                      waiting for tomorrow (e.g. --grace 0.5md)\n"
    "  -l, --local         read zoneless ISO input as local time\n";

static int have_program(const char *name)
{
    const char *path = getenv("PATH");
    char buf[1024];
    if (!path)
        return 0;
    while (*path) {
        size_t n = strcspn(path, ":");
        if (n && n + strlen(name) + 2 < sizeof buf) {
            memcpy(buf, path, n);
            snprintf(buf + n, sizeof buf - n, "/%s", name);
            if (access(buf, X_OK) == 0)
                return 1;
        }
        path += n;
        if (*path == ':')
            path++;
    }
    return 0;
}

int cmd_at(int argc, char **argv)
{
    static const struct option LONG[] = {{"wait", no_argument, NULL, 'w'},     {"systemd", no_argument, NULL, 'S'},
                                         {"atd", no_argument, NULL, 'A'},      {"print", no_argument, NULL, 'P'},
                                         {"grace", required_argument, NULL, 'g'}, {"local", no_argument, NULL, 'l'},
                                         {"help", no_argument, NULL, 'h'},     {NULL, 0, NULL, 0}};
    enum { M_AUTO, M_WAIT, M_SYSTEMD, M_ATD } mode = M_AUTO;
    int print_only = 0, local = 0, c, i, ncmd;
    int64_t grace = 0, target = 0, now_ns = 0;
    char err[512], stamp[EMT_BUFSIZE], cal[64], att[32];
    char **cmd;
    emt_wide_t now;
    when_t w;

    while ((c = getopt_long(argc, argv, "+wPg:lh", LONG, NULL)) != -1) {
        switch (c) {
        case 'w': mode = M_WAIT; break;
        case 'S': mode = M_SYSTEMD; break;
        case 'A': mode = M_ATD; break;
        case 'P': print_only = 1; break;
        case 'g':
            if (emt_parse_duration(optarg, &grace) != EMT_OK || grace < 0)
                die(EXIT_USAGE, "--grace takes a duration such as 0.5md");
            break;
        case 'l': local = 1; break;
        case 'h': fputs(AT_USAGE, stdout); return 0;
        default: fputs(AT_USAGE, stderr); return EXIT_USAGE;
        }
    }
    if (optind >= argc) {
        fputs(AT_USAGE, stderr);
        return EXIT_USAGE;
    }
    now = wide_now();
    if (parse_when(argv[optind], local, now, &w, err, sizeof err))
        die(EXIT_USAGE, "%s", err);
    optind++;
    if (optind < argc && eq(argv[optind], "--"))
        optind++;
    cmd = argv + optind;
    ncmd = argc - optind;
    if (ncmd == 0)
        die(EXIT_USAGE, "no command given (try 'emt at --help')");

    if (emt_wide_to_unix_ns(w.t, &target) != EMT_OK || emt_wide_to_unix_ns(now, &now_ns) != EMT_OK)
        die(EXIT_FAIL, "%s", emt_strerror(EMT_ERANGE));
    if (target <= now_ns) {
        if (w.day_implied && !w.has_offset) {
            if (now_ns - target > grace)
                target += EMT_NS_PER_DAY; /* the next occurrence is tomorrow */
        } else if (now_ns - target > grace) {
            emt_format_stamp(stamp, sizeof stamp, target, 5);
            die(EXIT_FAIL, "%s is in the past", stamp);
        }
    }
    exact_stamp(stamp, sizeof stamp, target);

    if (mode == M_AUTO && !print_only) {
        if (have_program("systemd-run"))
            mode = M_SYSTEMD;
        else if (have_program("at"))
            mode = M_ATD;
        else
            die(EXIT_FAIL, "neither systemd-run nor at(1) is available; use 'emt at --wait' in a shell you keep open");
    }

    if (mode == M_WAIT && !print_only) {
        if (sleep_until(target) != 0)
            die(EXIT_FAIL, "sleep failed: %s", strerror(errno));
        execvp(cmd[0], cmd);
        die(127, "%s: %s", cmd[0], strerror(errno));
    }

    /* systemd calendar time, to the microsecond and never early */
    {
        int64_t us_up = target, gy;
        emt_wide_t tw;
        int m, md;
        if (us_up % 1000)
            us_up += 1000 - us_up % 1000;
        tw = emt_wide_from_unix_ns(us_up);
        emt_civil_from_unix_day(tw.unix_day, &gy, &m, &md);
        snprintf(cal, sizeof cal, "%04lld-%02d-%02d ", (long long)gy, m, md);
        utc_clock(tw.ns_of_day, cal + strlen(cal), sizeof cal - strlen(cal));
        snprintf(cal + strlen(cal), sizeof cal - strlen(cal), " UTC");
    }
    /* at(1) takes local time to the minute: [[CC]YY]MMDDhhmm */
    {
        time_t tt;
        struct tm lt;
        emt_to_time_t(target, &tt);
        localtime_r(&tt, &lt);
        strftime(att, sizeof att, "%Y%m%d%H%M", &lt);
    }

    if (print_only || mode == M_AUTO) {
        printf("# to run at %s:\n", stamp);
        if (mode == M_AUTO || mode == M_SYSTEMD) {
            printf("systemd-run --user --on-calendar='%s' --timer-property=AccuracySec=1us --", cal);
            for (i = 0; i < ncmd; i++) {
                putchar(' ');
                put_shell_quoted(stdout, cmd[i]);
            }
            putchar('\n');
        }
        if (mode == M_AUTO || mode == M_ATD) {
            printf("echo ");
            {
                /* the at job is one shell line; print it single-quoted for echo */
                char line[4096];
                FILE *mem = tmpfile();
                size_t n;
                if (!mem)
                    die(EXIT_FAIL, "tmpfile: %s", strerror(errno));
                fprintf(mem, "emt at --wait --grace 2md %s --", stamp);
                for (i = 0; i < ncmd; i++) {
                    fputc(' ', mem);
                    put_shell_quoted(mem, cmd[i]);
                }
                rewind(mem);
                n = fread(line, 1, sizeof line - 1, mem);
                line[n] = '\0';
                fclose(mem);
                put_shell_quoted(stdout, line);
            }
            printf(" | at -t %s\n", att);
        }
        if (mode == M_AUTO || mode == M_WAIT) {
            printf("emt at --wait %s --", stamp);
            for (i = 0; i < ncmd; i++) {
                putchar(' ');
                put_shell_quoted(stdout, cmd[i]);
            }
            putchar('\n');
        }
        return 0;
    }

    if (mode == M_SYSTEMD) {
        char **av = (char **)calloc((size_t)ncmd + 8, sizeof *av);
        char oncal[96];
        int k = 0;
        if (!av)
            die(EXIT_FAIL, "out of memory");
        snprintf(oncal, sizeof oncal, "--on-calendar=%s", cal);
        av[k++] = (char *)"systemd-run";
        av[k++] = (char *)"--user";
        av[k++] = oncal;
        av[k++] = (char *)"--timer-property=AccuracySec=1us";
        av[k++] = (char *)"--";
        for (i = 0; i < ncmd; i++)
            av[k++] = cmd[i];
        av[k] = NULL;
        execvp(av[0], av);
        die(127, "systemd-run: %s", strerror(errno));
    }

    /* at(1): feed the job on stdin */
    {
        int fds[2], status;
        pid_t pid;
        FILE *job;
        if (pipe(fds) != 0)
            die(EXIT_FAIL, "pipe: %s", strerror(errno));
        pid = fork();
        if (pid < 0)
            die(EXIT_FAIL, "fork: %s", strerror(errno));
        if (pid == 0) {
            dup2(fds[0], STDIN_FILENO);
            close(fds[0]);
            close(fds[1]);
            execlp("at", "at", "-t", att, (char *)NULL);
            fprintf(stderr, "%s: at: %s\n", progname, strerror(errno));
            _exit(127);
        }
        close(fds[0]);
        job = fdopen(fds[1], "w");
        if (!job)
            die(EXIT_FAIL, "fdopen: %s", strerror(errno));
        fprintf(job, "emt at --wait --grace 2md %s --", stamp);
        for (i = 0; i < ncmd; i++) {
            fputc(' ', job);
            put_shell_quoted(job, cmd[i]);
        }
        fputc('\n', job);
        fclose(job);
        if (waitpid(pid, &status, 0) < 0 || !WIFEXITED(status) || WEXITSTATUS(status) != 0)
            die(EXIT_FAIL, "at(1) refused the job");
    }
    return 0;
}
