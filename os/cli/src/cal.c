/* emt cal: a week-year laid out as four 13-week quarters, with the leap week shown apart. */
#include "emtcli.h"

#include <getopt.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static const char CAL_USAGE[] =
    "Usage: emt cal [-1] [-g] [--color=WHEN] [WEEK-YEAR]\n"
    "\n"
    "Print a week-year: four quarters of 13 weeks (91 days) each, and, in a long\n"
    "year, the leap week (days 364-370), which belongs to no quarter.\n"
    "Every week-year starts on a Monday, so a day number always falls on the same\n"
    "weekday (day mod 7: 0 = Monday).  Weeks are numbered 1-53, as ISO 8601 numbers\n"
    "them, and quarters Q1-Q4; day numbers count from 0.\n"
    "\n"
    "  -1, --one-column    quarters one below the other (default: two side by side)\n"
    "  -g, --gregorian     add the Gregorian date of each week's Monday (implies -1)\n"
    "      --color=WHEN    highlight today: auto (default), always, never\n"
    "  WEEK-YEAR           default: the current week-year. It is the ISO week-numbering\n"
    "                      year, not the Gregorian year.\n";

static int today_day = -1; /* day number to highlight, or -1 */
static int use_color;

static void put_week(int64_t start_unix_day, int week, int gregorian)
{
    int d;
    if (gregorian) {
        int64_t gy;
        int m, md;
        emt_civil_from_unix_day(start_unix_day + week * 7, &gy, &m, &md);
        printf("%04lld-%02d-%02d  ", (long long)gy, m, md);
    }
    printf("%2d", week + 1); /* the 1-based week label (SPEC section 3a) */
    for (d = week * 7; d < week * 7 + 7; d++) {
        if (d == today_day && use_color)
            printf(" \033[7m%03d\033[0m", d);
        else if (d == today_day)
            printf("[%03d", d);
        else if (d == today_day + 1 && d % 7 != 0 && !use_color)
            printf("]%03d", d);
        else
            printf(" %03d", d);
    }
    if (today_day == week * 7 + 6 && !use_color)
        putchar(']');
}

static void put_header(int gregorian)
{
    if (gregorian)
        printf("%-12s", "Monday");
    printf("wk Mon Tue Wed Thu Fri Sat Sun");
}

int cmd_cal(int argc, char **argv)
{
    static const struct option LONG[] = {{"one-column", no_argument, NULL, '1'},
                                         {"gregorian", no_argument, NULL, 'g'},
                                         {"color", required_argument, NULL, 'c'},
                                         {"help", no_argument, NULL, 'h'},
                                         {NULL, 0, NULL, 0}};
    int one = 0, greg = 0, c, len, q, r;
    const char *color = "auto";
    emt_fields_t now;
    int64_t wy, start;

    while ((c = getopt_long(argc, argv, "1gh", LONG, NULL)) != -1) {
        switch (c) {
        case '1': one = 1; break;
        case 'g': greg = one = 1; break;
        case 'c': color = optarg; break;
        case 'h': fputs(CAL_USAGE, stdout); return 0;
        default: fputs(CAL_USAGE, stderr); return EXIT_USAGE;
        }
    }
    if (strcmp(color, "always") == 0)
        use_color = 1;
    else if (strcmp(color, "never") == 0)
        use_color = 0;
    else if (strcmp(color, "auto") == 0)
        use_color = isatty(STDOUT_FILENO);
    else
        die(EXIT_USAGE, "--color takes auto, always or never");

    emt_fields_from_wide(wide_now(), &now);
    wy = now.week_year;
    if (optind < argc) {
        char *end;
        long long v = strtoll(argv[optind], &end, 10);
        if (*end || end == argv[optind])
            die(EXIT_USAGE, "'%s' is not a week-year", argv[optind]);
        wy = v;
        if (optind + 1 < argc)
            die(EXIT_USAGE, "too many arguments");
    }
    len = emt_year_length(wy);
    if (len < 0 || emt_year_start(wy, &start) != EMT_OK)
        die(EXIT_FAIL, "week-year %lld: %s", (long long)wy, emt_strerror(EMT_ERANGE));
    today_day = wy == now.week_year ? now.day : -1;

    {
        char title[96], ys[24];
        int width = one ? (greg ? 42 : 30) : 66;
        int pad;
        snprintf(ys, sizeof ys, "%s%04lld", wy < 0 ? "-" : "", (long long)(wy < 0 ? -wy : wy));
        snprintf(title, sizeof title, "Week-year %s  (%d days, %s)", ys, len, len == 371 ? "long: has a leap week" : "short");
        pad = (width - (int)strlen(title)) / 2;
        printf("%*s%s\n", pad > 0 ? pad : 0, "", title);
    }

    if (one) {
        for (q = 0; q < 4; q++) {
            printf("\nQ%d  (days %03d-%03d)\n", q + 1, q * 91, q * 91 + 90);
            put_header(greg);
            putchar('\n');
            for (r = 0; r < 13; r++) {
                put_week(start, q * 13 + r, greg);
                putchar('\n');
            }
        }
    } else {
        for (q = 0; q < 4; q += 2) {
            printf("\nQ%d  (days %03d-%03d)                  Q%d  (days %03d-%03d)\n", q + 1, q * 91, q * 91 + 90,
                   q + 2, q * 91 + 91, q * 91 + 181);
            put_header(0);
            printf("      ");
            put_header(0);
            putchar('\n');
            for (r = 0; r < 13; r++) {
                put_week(start, q * 13 + r, 0);
                /* keep the columns aligned whether or not a ']' was printed */
                printf(today_day == (q * 13 + r) * 7 + 6 && !use_color ? "     " : "      ");
                put_week(start, (q + 1) * 13 + r, 0);
                putchar('\n');
            }
        }
    }
    if (len == 371) {
        printf("\nLeap week  (days 364-370, week 53; belongs to no quarter)\n");
        put_header(greg);
        putchar('\n');
        put_week(start, 52, greg);
        putchar('\n');
    }
    if (today_day >= 0) {
        char b[EMT_BUFSIZE], words[EMT_BUFSIZE];
        emt_format_wide(b, sizeof b, EMT_FORM_STAMP, wide_now(), 0);
        emt_format_words_wide(words, sizeof words, wide_now(), EMT_WORDS_DISPLAY);
        printf("\nToday is %s: %s.\n", b, words);
    }
    return 0;
}
