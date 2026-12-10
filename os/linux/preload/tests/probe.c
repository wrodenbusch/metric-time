/* A small dynamically linked program that formats time the ordinary way.  The tests
 * run it with and without the shim preloaded.
 *   probe strftime FORMAT UNIX_SECONDS [local|utc|naive] [BUFSIZE]
 *   probe ctime UNIX_SECONDS | asctime UNIX_SECONDS | ctime_r UNIX_SECONDS
 *   probe wcsftime FORMAT UNIX_SECONDS */
#define _GNU_SOURCE 1
#include <locale.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <wchar.h>

int main(int argc, char **argv)
{
    time_t t;
    struct tm tm;
    setlocale(LC_ALL, "");
    if (argc >= 4 && strcmp(argv[1], "strftime") == 0) {
        size_t size = argc > 5 ? (size_t)atol(argv[5]) : 256, r;
        char *buf = (char *)malloc(size ? size : 1);
        const char *how = argc > 4 ? argv[4] : "local";
        t = (time_t)atoll(argv[3]);
        if (strcmp(how, "utc") == 0) {
            gmtime_r(&t, &tm);
        } else {
            localtime_r(&t, &tm);
            if (strcmp(how, "naive") == 0) {
                tm.tm_zone = NULL;
                tm.tm_gmtoff = 0;
            }
        }
        buf[0] = '\0';
        r = strftime(buf, size, argv[2], &tm);
        printf("%zu:%s\n", r, r ? buf : "");
        return 0;
    }
    if (argc == 4 && strcmp(argv[1], "wcsftime") == 0) {
        wchar_t wfmt[128], wout[128];
        size_t r;
        t = (time_t)atoll(argv[3]);
        localtime_r(&t, &tm);
        mbstowcs(wfmt, argv[2], 127);
        wfmt[127] = 0;
        r = wcsftime(wout, 128, wfmt, &tm);
        printf("%zu:%ls\n", r, r ? wout : L"");
        return 0;
    }
    if (argc == 3) {
        char buf[64];
        t = (time_t)atoll(argv[2]);
        if (strcmp(argv[1], "ctime") == 0) {
            fputs(ctime(&t), stdout);
            return 0;
        }
        if (strcmp(argv[1], "ctime_r") == 0) {
            fputs(ctime_r(&t, buf), stdout);
            return 0;
        }
        if (strcmp(argv[1], "asctime") == 0) {
            fputs(asctime(localtime(&t)), stdout);
            return 0;
        }
        if (strcmp(argv[1], "chop") == 0) { /* the classic fixed-offset users of ctime() */
            char *c = ctime(&t);
            c[24] = '\0';
            printf("[%s] [%.12s]\n", c, c + 4);
            return 0;
        }
    }
    fprintf(stderr, "usage: probe ...\n");
    return 2;
}
