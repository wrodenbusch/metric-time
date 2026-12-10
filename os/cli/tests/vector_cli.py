#!/usr/bin/env python3
"""Drive the emt binary with rows of vectors/vectors.json.

Usage: vector_cli.py EMT_BINARY VECTORS_JSON [SAMPLE]

For a deterministic sample of `instants` (default 400 rows, spread over the whole file,
which spans years -5000..20000): convert the stamp to fields and back through every
output form, and cross-check the ISO 8601 conversion both ways against Python's own
proleptic Gregorian arithmetic.  Then all parse_ok / parse_bad / time_ok / time_bad rows.
Prints a count and exits non-zero on any mismatch.
"""
import json
import subprocess
import sys

NS_PER_DAY = 86_400_000_000_000


def civil(unix_day):
    z = unix_day + 719468
    era = z // 146097
    doe = z - era * 146097
    yoe = (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365
    doy = doe - (365 * yoe + yoe // 4 - yoe // 100)
    mp = (5 * doy + 2) // 153
    d = doy - (153 * mp + 2) // 5 + 1
    m = mp + (3 if mp < 10 else -9)
    return yoe + era * 400 + (m <= 2), m, d


def iso(ns):
    day, rem = divmod(ns, NS_PER_DAY)
    y, m, d = civil(day)
    sec, sub = divmod(rem, 10**9)
    ys = f"{y:04d}" if 0 <= y <= 9999 else f"{'-' if y < 0 else '+'}{abs(y):04d}"
    return f"{ys}-{m:02d}-{d:02d}T{sec // 3600:02d}:{sec // 60 % 60:02d}:{sec % 60:02d}.{sub:09d}Z"


def main():
    emt, path = sys.argv[1], sys.argv[2]
    sample = int(sys.argv[3]) if len(sys.argv) > 3 else 400
    v = json.load(open(path, encoding="utf-8"))
    checks = fails = 0

    def run(*args):
        p = subprocess.run([emt, *args], capture_output=True, text=True)
        return p.returncode, p.stdout.strip(), p.stderr.strip()

    def expect(got, want, what):
        nonlocal checks, fails
        checks += 1
        if got != want:
            fails += 1
            if fails <= 20:
                print(f"FAIL {what}: got {got!r} want {want!r}", file=sys.stderr)

    rows = v["instants"]
    step = max(1, len(rows) // sample)
    for r in rows[::step]:
        ns = int(r["unix_ns"])
        # stamp9 names an interval; its start is what every conversion below is checked against
        start = ns - (int(r["ns_of_day"]) % 86400)
        src = r["stamp9"]
        rc, out, _ = run("-d", src, "-f", "fields")
        got = dict(line.split("=") for line in out.splitlines())
        for k in ("week_year", "day", "weekday", "week", "quarter", "mjd_day"):
            expect(int(got.get(k, "-999999")), r[k], f"{src} {k}")
        expect(got.get("leap_week"), str(int(r["leap_week"])), f"{src} leap_week")
        expect(got.get("long_year"), str(int(r["long_year"])), f"{src} long_year")
        tmpl = "+%3S|%5S|%9S|%E|%3R|%3U|%3h|%T|%5T|%C|%5C|%0J|%3J|%5J"
        want = "|".join(r[k] for k in ("stamp3", "stamp5", "stamp9", "date", "restricted3", "url3", "short3",
                                       "time3", "time5", "clock3", "clock5", "mjd0", "mjd3", "mjd5"))
        expect(run("-d", src, tmpl)[1], want, f"{src} template")
        expect(run("-d", src, "-I", "-p", "9")[1], iso(start), f"{src} -> ISO")
        expect(run("-d", iso(start), "-p", "9")[1], src, f"{iso(start)} -> stamp")
        expect(run("-d", r["url3"], "-p", "3")[1], r["stamp3"], f"{r['url3']} url input")
        expect(run("-d", r["restricted3"], "-f", "restricted")[1], r["restricted3"], "restricted round trip")
        if -2**63 <= start < 2**63:
            expect(run("-d", src, "-f", "unix-ns")[1], str(start), f"{src} unix-ns")
            sec, sub = divmod(abs(start), 10**9)  # a signed decimal number, not a timespec
            expect(run("-d", f"unix:{'-' if start < 0 else ''}{sec}.{sub:09d}", "-p", "9")[1], src, "unix: input")

    for r in v["parse_ok"]:
        ns = int(r["unix_ns"])
        expect(run("-d", r["input"], "-I", "-p", "9")[1], iso(ns), f"parse_ok {r['input']}")
    for s in v["parse_bad"]:
        if s in ("", "534emt", "2026%40346.534"):
            continue  # to -d, '' means now, and a time alone and the URL form are valid input
        rc, out, _ = run("-d", s)
        expect((rc, out), (2, ""), f"parse_bad {s!r}")
    for r in v["time_ok"]:
        rc, out, _ = run("-d", r["input"], "-f", "fields")
        got = dict(line.split("=") for line in out.splitlines())
        expect(got.get("ns_of_day"), r["ns_of_day"], f"time_ok {r['input']}")
    for s in v["time_bad"]:
        if s == "":
            continue
        rc, out, _ = run("-d", s, "-f", "time")
        # a few of these are valid as something else (none are); all must be rejected
        expect((rc, out), (2, ""), f"time_bad {s!r}")

    print(f"vector_cli: {checks} checks, {fails} failures ({len(rows[::step])} instants sampled)")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
