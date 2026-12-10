#!/usr/bin/env python3
"""Batch-protocol driver for the `emt` command-line tool in os/cli (see PROTOCOL.md).

The tool has no batch mode, so this is the one driver that starts a process per request (run
in parallel). Each request becomes the documented command line; nothing is computed here
beyond writing an integer nanosecond count as the tool's `unix:SECONDS.NNNNNNNNN` input and
reading its `key=value` field output.

    format      emt --date=unix:S.N -f FORM -p P          (date: -f date; an instant the unix:
                                                           reader refuses as out of range is UNSUPPORTED)
    parse(url)  emt --date=STRING -f unix-ns               (unix-ns output is 64-bit only:
                                                           "does not fit" answers UNSUPPORTED)
    time        emt --date=STRING -f fields  -> ns_of_day
    fields      emt --date=unix:S.N -f fields
    duration    emt diff -u UNIT -p P unix:0 unix:S.N
    parsedur.   emt add -f unix-ns unix:0 -- STRING
    spoken      emt --date=NNNemt --say
    plusyears, yearinfo, fromfields: no such command -> UNSUPPORTED
"""
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

EMT = os.environ.get("EMT_CLI") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "..", "os", "cli", "build", "emt")
KEYS = ("week_year", "day", "ns_of_day", "weekday", "week", "quarter", "leap_week", "long_year", "mjd_day")
ENV = dict(os.environ, LC_ALL="C", TZ="UTC")


def unix(ns):
    a = abs(ns)
    return f"unix:{'-' if ns < 0 else ''}{a // 10**9}.{a % 10**9:09d}"


def emt(*args):
    p = subprocess.run([EMT, *args], capture_output=True, env=ENV)
    return p.returncode, p.stdout.decode("utf-8", "replace").rstrip("\n"), p.stderr.decode("utf-8", "replace")


def unix_input_limit(err):
    # The unix: reader stops at about 4e14 s (+-12.7 million years), short of the tool's
    # +-999,999,999 week-years: the instant cannot be given to the tool at all.
    return "'unix:" in err and "outside the representable range" in err


def fields(out):
    kv = dict(line.split("=", 1) for line in out.split("\n"))
    return kv


def answer(line):
    f = line.split("\t")
    op = f[0]
    if op == "format":
        form, p, ns = f[1], f[2], int(f[3])
        rc, out, err = emt("--date=" + unix(ns), "-f", form, *([] if form == "date" else ["-p", p]))
        return out if rc == 0 else "UNSUPPORTED" if unix_input_limit(err) else "ERR"
    if op in ("parse", "parseurl"):
        rc, out, err = emt("--date=" + f[1], "-f", "unix-ns")
        if rc != 0:
            return "UNSUPPORTED" if "does not fit in 64-bit" in err else "ERR"
        return out
    if op == "time":
        rc, out, _ = emt("--date=" + f[1], "-f", "fields")
        return fields(out)["ns_of_day"] if rc == 0 else "ERR"
    if op == "fields":
        rc, out, err = emt("--date=" + unix(int(f[1])), "-f", "fields")
        if rc != 0:
            return "UNSUPPORTED" if unix_input_limit(err) else "ERR"
        kv = fields(out)
        return " ".join(kv[k] for k in KEYS)
    if op == "duration":
        rc, out, _ = emt("diff", "-u", f[1], "-p", f[2], "unix:0", unix(int(f[3])))
        return out if rc == 0 else "ERR"
    if op == "parseduration":
        rc, out, _ = emt("add", "-f", "unix-ns", "unix:0", "--", f[1])
        return out if rc == 0 else "ERR"
    if op == "spoken":
        rc, out, _ = emt(f"--date={int(f[1]):03d}emt", "--say")
        return out if rc == 0 else "ERR"
    if op in ("plusyears", "yearinfo", "fromfields"):
        return "UNSUPPORTED"
    return "ERR"


def safe(line):
    try:
        return answer(line)
    except Exception:
        return "ERR"


lines = sys.stdin.buffer.read().decode("utf-8").split("\n")[:-1]
with ThreadPoolExecutor(max_workers=int(os.environ.get("EMT_JOBS", "96"))) as pool:
    out = list(pool.map(safe, lines, chunksize=64))
sys.stdout.write("".join(a + "\n" for a in out))
