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

    # draft-5 sections.  roundtrip: every 4th row; the rest are small and run whole.
    def ns_of(stamp_like):  # through the binary, as (unix_day, ns_of_day) so that any range works
        rc, out, _ = run("-d", stamp_like, "-f", "fields")
        got = dict(line.split("=") for line in out.splitlines()) if rc == 0 else {}
        return (int(got["mjd_day"]) - 40587) * NS_PER_DAY + int(got["ns_of_day"]) if got else None
    for r in v["roundtrip"][::4]:
        for p in (12, 14, 18):
            want = int(r[f"parsed{p}"])
            expect(ns_of(r[f"stamp{p}"]), want, f"roundtrip {r[f'stamp{p}']}")
            expect(ns_of(r[f"mjd{p}"]), want, f"roundtrip {r[f'mjd{p}']}")
            expect(run("-d", r[f"stamp{p}"], "-p", str(p))[1], r[f"stamp{p}"], "format(parse(s), p) == s")
            expect(run("-d", r[f"mjd{p}"], "-f", "mjd", "-p", str(p))[1], r[f"mjd{p}"], "format(parse(mjd), p) == mjd")
        rc, out, _ = run("-d", r["time18"], "-f", "fields")
        got = dict(line.split("=") for line in out.splitlines())
        expect(int(got.get("ns_of_day", -1)), int(r["unix_ns"]) % NS_PER_DAY, f"time18 {r['time18']}")
        expect(run("-d", r["time18"], "-f", "time", "-p", "18")[1], r["time18"], "time18 formats back")
    for r in v["duration_ok"]:
        ns = int(r["ns"])
        rc, out, _ = run("add", "-f", "unix-ns", "unix:0", "--", r["input"])
        if -2**63 <= ns < 2**63:
            expect((rc, out), (0, str(ns)), f"duration_ok {r['input']}")
        else:
            expect(rc, 1, f"duration_ok beyond int64 {r['input']}")
    for s in v["duration_bad"]:
        if s == "":
            continue  # argv cannot distinguish it from a missing argument
        rc, out, _ = run("add", "unix:0", "--", s)
        expect((rc, out), (2, ""), f"duration_bad {s!r}")
    for r in v["duration_roundtrip"][::4]:
        for key in ("d18", "d14", "md15", "ud12", "d6"):
            rc, out, _ = run("add", "-f", "unix-ns", "unix:0", "--", r[key])
            expect((rc, out), (0, r[f"parsed_{key}"]), f"duration_roundtrip {r[key]}")
        ns = int(r["ns"])  # and formatting, through diff
        for key, unit, p in (("d18", "d", 18), ("md15", "md", 15), ("ud12", "ud", 12), ("d6", "d", 6)):
            a = "unix:0" if ns >= 0 else f"unix:{-ns // 10**9}.{-ns % 10**9:09d}"
            b = f"unix:{ns // 10**9}.{ns % 10**9:09d}" if ns >= 0 else "unix:0"
            expect(run("diff", "-u", unit, "-p", str(p), a, b)[1], r[key], f"duration format {key} of {ns}")
    for r in v["spoken"]:
        expect(run("-d", f"{r['millidays']:03d}emt", "--say")[1], r["text"], f"spoken {r['millidays']}")

    # draft 6: dates in words, the 1-based labels, strict reading, and `emt next`
    styles = ("day", "quarter", "season", "year", "week", "display")
    for r in v["words"]:
        y = r["week_year"]
        date = f"{'-' if y < 0 else ''}{abs(y):04d}@{int(r['day'].split()[-1]):03d}"
        rc, out, _ = run("-d", date, "-f", "fields")
        got = dict(line.split("=", 1) for line in out.splitlines())
        for k in ("iso_week", "iso_weekday", "quarter_number", "week_of_quarter"):
            expect(got.get(k), "" if r[k] is None else str(r[k]), f"{date} {k}")
        expect(got.get("weekday_name"), r["weekday_name"], f"{date} weekday_name")
        for st in styles:
            expect(run("-d", date, "-f", f"words-{st}")[1], r[st], f"{date} words-{st}")
            if st != "display":
                expect(run("-d", r[st], "-f", "date")[1], date, f"read back {r[st]!r}")
        expect(run("-d", date, "+%P")[1], r["display"], f"{date} %P")
    for s in v["words_bad"]:
        rc, out, _ = run("-d", s)
        expect((rc, out), (2, ""), f"words_bad {s!r}")
    ords = {1: "first", 2: "second", 3: "third", 4: "fourth", 5: "fifth", 6: "sixth", 7: "seventh",
            8: "eighth", 9: "ninth", 10: "tenth", 11: "eleventh", 12: "twelfth", 13: "thirteenth", -1: "last"}
    wds = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    n_next = 0
    for r in v["next_quarterly"]:
        if r["n"] not in ords:
            continue  # emt next speaks only the phrasings of SPEC section 3a ("last" is the only negative)
        a = int(r["after_unix_ns"])
        after = f"unix:{'-' if a < 0 else ''}{abs(a) // 10**9}.{abs(a) % 10**9:09d}"
        nxt = int(r["next_unix_ns"])
        want = run("-d", f"unix:{nxt // 10**9}", "-f", "date")[1]
        rc, out, _ = run("next", "-d", after, f"{ords[r['n']]} {wds[r['iso_weekday'] - 1]} of the quarter")
        expect((rc, out.split("  ")[0]), (0, want), f"next_quarterly {r}")
        n_next += 1
    expect(n_next > 0, True, "next_quarterly rows exercised")

    # draft 7: moons, durations in dd/cd and in words
    for r in v["moons"]:
        y = r["week_year"]
        date = f"{'-' if y < 0 else ''}{abs(y):04d}@{r['day']:03d}"
        got = dict(line.split("=", 1) for line in run("-d", date, "-f", "fields")[1].splitlines())
        expect((got.get("moon"), got.get("day_of_moon")),
               ("" if r["moon"] is None else str(r["moon"]), "" if r["day_of_moon"] is None else str(r["day_of_moon"])),
               f"{date} moon fields")
        expect(run("-d", date, "-f", "words-moon")[1], r["words"], f"{date} words-moon")
        expect(run("-d", r["words"], "-f", "date")[1], date, f"read back {r['words']!r}")
    for s in v["moons_bad"]:
        rc, out, _ = run("-d", s)
        expect((rc, out), (2, ""), f"moons_bad {s!r}")

    def unix(ns):
        return f"unix:{'-' if ns < 0 else ''}{abs(ns) // 10**9}.{abs(ns) % 10**9:09d}"

    for r in v["duration_units"]:
        ns = int(r["ns"])
        for u, p in (("dd", 13), ("cd", 12), ("cd", 2)):
            expect(run("diff", "-u", u, "-p", str(p), "unix:0", unix(ns))[1], r[f"{u}{p}"], f"diff -u {u} -p {p} {ns}")
    for r in v["duration_words"]:
        ns = int(r["ns"])
        for args, k in ((["-w"], "auto_short"), (["--formal"], "auto_formal"), (["-w", "-u", "cd"], "short_cd0"),
                        (["--formal", "-u", "dd", "-p", "1"], "formal_dd1"), (["-w", "-u", "d", "-p", "3"], "short_d3")):
            expect(run("diff", *args, "unix:0", unix(ns))[1], r[k], f"diff {' '.join(args)} {ns}")
    for r in v["duration_words_ok"]:
        ns = int(r["ns"])
        if not -2**62 < ns < 2**62:
            continue
        expect(run("add", "-f", "unix-ns", "unix:0", "--", r["input"])[1], str(ns), f"add {r['input']!r}")
    for s in v["duration_words_bad"]:
        if not s or s.startswith("-"):
            continue  # an empty argument or an option-like one says nothing about the words reader
        expect(run("add", "unix:0", s)[0], 2, f"duration_words_bad {s!r}")

    print(f"vector_cli: {checks} checks, {fails} failures ({len(rows[::step])} instants sampled)")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
