#!/usr/bin/env python3
"""Cross-language check of the Go, Rust and C++ libraries against the reference.

Generates random requests (formatting in every form and precision, parsing of formatted
and of mutated strings, fields, durations, year arithmetic), computes the expected answer
with reference/emt_ref.py, sends the same requests to each command-line tool's `batch`
mode and compares every line. It also chains the tools: a stamp formatted by one is
parsed by the next.

    crosscheck.py [--n 200000] [--seed 1] NAME=PATH [NAME=PATH ...]

e.g. crosscheck.py go=libs/go/build/emt rust=libs/rust/target/release/emt cpp=libs/cpp/build/emt

The libraries support week-years -999,999,999..999,999,999 and 0-18 fraction digits;
the reference is unbounded, so a reference answer outside those limits is expected to be
an error ("ERR") from the tools.
"""
import argparse
import json
import os
import random
import shlex
import subprocess
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "reference"))
import emt_ref as ref  # noqa: E402

NS = ref.NS_PER_DAY
MIN_NS = ref.year_start(-999_999_999) * NS
MAX_NS = ref.year_start(1_000_000_000) * NS - 1
FORMS = {
    "stamp": (ref.format_stamp, 0), "restricted": (ref.format_restricted, 0), "url": (ref.format_url, 0),
    "short": (ref.format_short, 0), "time": (ref.format_time, 3), "clock": (ref.format_clock, 1),
    "mjd": (ref.format_mjd, 0),
}
ALPHABET = "0123456789@.-emtMJD %+,4"


def random_instant(rng):
    """Random instants, weighted toward the places where implementations go wrong."""
    kind = rng.randrange(9)
    if kind == 0:  # around now
        ns = rng.randrange(1_700_000_000 * 10**9, 1_900_000_000 * 10**9)
    elif kind == 1:  # the vectors' span, about -5000 to 20000
        ns = rng.randrange(-220_000 * 10**15, 565_000 * 10**15)
    elif kind == 2:  # the Unix and MJD epochs and the int64 edges, where signs and widths change
        ns = rng.choice([0, -ref.MJD_UNIX_EPOCH * NS, -(2**63), 2**63 - 1]) + rng.randrange(-3 * NS, 3 * NS)
    elif kind == 3:  # around a year boundary
        y = rng.randrange(-10_000, 30_000)
        ns = ref.year_start(y) * NS + rng.randrange(-2 * NS, 2 * NS)
    elif kind == 4:  # inside a leap week (days 364-370 of a long year)
        y = rng.randrange(-6_000, 21_000)
        while not ref.is_long_year(y):
            y += 1
        ns = (ref.year_start(y) + rng.randrange(363, 371)) * NS + rng.randrange(NS)
    elif kind == 5:  # before 1970, within int64: negative Unix time that every library can hold
        ns = -rng.randrange(1, 2**63)
    elif kind == 6:  # negative and small years, where year formatting and floor division bite
        y = rng.choice([-1, 0, 1, -44, -9999, -10000, 9999, 10000, rng.randrange(-12_000, 1_000)])
        ns = (ref.year_start(y) + rng.randrange(0, ref.year_length(y))) * NS + rng.randrange(NS)
    elif kind == 7:  # within int64, uniformly
        ns = rng.randrange(-(2**63), 2**63)
    else:  # anywhere in the widest supported range
        ns = rng.randrange(MIN_NS, MAX_NS + 1)
    snap = rng.randrange(7)
    if snap == 0:
        ns -= ns % NS
    elif snap == 1:
        ns = ns - ns % NS + NS - 1
    elif snap == 2:
        ns -= ns % 10**9
    elif snap == 3:  # exactly on a milliday, or one nanosecond either side
        ns = ns - ns % (NS // 1000) + rng.choice([-1, 0, 1])
    return max(MIN_NS, min(MAX_NS, ns))


def mutate(rng, s):
    b = list(s)
    for _ in range(rng.randrange(1, 4)):
        at = rng.randrange(len(b) + 1)
        op = rng.randrange(3)
        if op == 0 and at < len(b):
            b[at] = rng.choice(ALPHABET)
        elif op == 1 and at < len(b):
            del b[at]
        else:
            b.insert(at, rng.choice(ALPHABET))
    return "".join(b)


def expect(fn, *args):
    try:
        return fn(*args)
    except (ValueError, KeyError):
        return "ERR"


def in_range(ns):
    return ns if isinstance(ns, int) and MIN_NS <= ns <= MAX_NS else "ERR"


def fields_line(ns):
    f = ref.from_unix_ns(ns)
    return " ".join(str(int(f[k])) for k in
                    ("week_year", "day", "ns_of_day", "weekday", "week", "quarter", "leap_week", "long_year", "mjd_day"))


def plus_years(ns, n, mode):
    f = ref.from_unix_ns(ns)
    y, d = ref.plus_years(f["week_year"], f["day"], n, "clamp" if mode == "clamp" else "error")
    if not -999_999_999 <= y <= 999_999_999:
        return "ERR"
    return ref.to_unix_ns(y, d, f["ns_of_day"])


def build(rng, n):
    """-> list of (request line, expected answer)."""
    cases = []
    for _ in range(n):
        ns = random_instant(rng)
        kind = rng.randrange(10)
        if kind <= 2:
            name = rng.choice(list(FORMS))
            fn, low = FORMS[name]
            p = rng.choice([rng.randrange(0, 19), rng.randrange(12, 19)]) if rng.randrange(20) else rng.choice([19, 25, 0, 1, 2])
            want = fn(ns, p) if low <= p <= 18 else "ERR"
            cases.append((f"format\t{name}\t{p}\t{ns}", want))
            if name in ("stamp", "restricted", "mjd") and want != "ERR":
                cases.append((f"parse\t{want}", in_range(expect(ref.parse, want))))
            if name == "url" and want != "ERR":
                cases.append((f"parseurl\t{want}", in_range(expect(ref.parse_url, want))))
                cases.append((f"parse\t{want}", "ERR"))
            if name == "time" and want != "ERR":
                cases.append((f"time\t{want}", expect(ref.parse_time, want)))
        elif kind == 3:
            cases.append((f"format\tdate\t{rng.randrange(0, 30)}\t{ns}", ref.format_stamp(ns, 0)))
        elif kind == 4:
            cases.append((f"fields\t{ns}", fields_line(ns)))
            md = rng.randrange(-3, 1003)
            cases.append((f"spoken\t{md}", expect(ref.spoken, md)))
            y = rng.choice([rng.randrange(-6000, 21000), rng.randrange(1900, 2200)])
            cases.append((f"yearinfo\t{y}", f"{ref.year_start(y)} {ref.year_length(y)}"))
            f = ref.from_unix_ns(ns)
            d = rng.choice([f["day"], f["day"], 363, 364, 370, 371, 0])
            t = rng.choice([f["ns_of_day"], 0, NS - 1, NS])
            cases.append((f"fromfields\t{f['week_year']}\t{d}\t{t}", in_range(expect(ref.to_unix_ns, f["week_year"], d, t))))
        elif kind <= 6:
            seed = rng.choice([ref.format_stamp, ref.format_restricted, ref.format_mjd, ref.format_url])(ns, rng.randrange(0, 19))
            s = mutate(rng, seed)
            cases.append((f"parse\t{s}", in_range(expect(ref.parse, s))))
            cases.append((f"parseurl\t{s}", in_range(expect(ref.parse_url, s))))
        elif kind == 7:
            s = ref.format_time(ns, rng.randrange(3, 19))
            if rng.randrange(3) == 0:
                s = s[:-3] + " EMT"
            if rng.randrange(2):
                s = mutate(rng, s)
            cases.append((f"time\t{s}", expect(ref.parse_time, s)))
        elif kind == 8:
            d = rng.choice([rng.randrange(-(2**63), 2**63), rng.randrange(-10 * NS, 10 * NS), 0, -(2**63), 2**63 - 1])
            unit, p = rng.choice(["d", "md", "ud"]), rng.randrange(0, 19)
            text = ref.format_duration(d, unit, p)
            cases.append((f"duration\t{unit}\t{p}\t{d}", text))
            if rng.randrange(2):
                text = mutate(rng, text)
            # The tools' batch mode answers in int64 nanoseconds; beyond that is an error.
            back = expect(ref.parse_duration, text)
            cases.append((f"parseduration\t{text}", back if back != "ERR" and -(2**63) <= back < 2**63 else "ERR"))
        else:
            years = rng.choice([1, -1, rng.randrange(-30, 30), rng.randrange(-5000, 5000)])
            mode = rng.choice(["clamp", "error"])
            cases.append((f"plusyears\t{ns}\t{years}\t{mode}", expect(plus_years, ns, years, mode)))
    return [(q, str(a)) for q, a in cases]


def run(path, lines):
    out = subprocess.run(shlex.split(path) + ([] if path.endswith("-batch.sh") else ["batch"]), input="\n".join(lines) + "\n", capture_output=True, text=True, check=True)
    answers = out.stdout.split("\n")[:-1]
    if len(answers) != len(lines):
        raise SystemExit(f"{path}: {len(answers)} answers for {len(lines)} requests")
    return answers


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--n", type=int, default=200_000)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--show", type=int, default=10, help="mismatches to print per tool")
    ap.add_argument("--dump", help="append every mismatch to this file as JSON lines")
    ap.add_argument("--skip", action="append", default=[], metavar="NAME:op,op", help="operations a tool does not implement")
    ap.add_argument("--no-chain", action="store_true", help="skip the format-in-one, parse-in-the-next chain")
    ap.add_argument("tools", nargs="+", metavar="NAME=PATH")
    args = ap.parse_args()
    tools = dict(t.split("=", 1) for t in args.tools)  # PATH may be a whole command line
    rng = random.Random(args.seed)
    cases = build(rng, args.n)
    requests = [q for q, _ in cases]
    kinds = {}
    for q, a in cases:
        k = q.split("\t", 1)[0]
        ok, err = kinds.get(k, (0, 0))
        kinds[k] = (ok + (a != "ERR"), err + (a == "ERR"))
    bad = 0
    # --skip NAME:op,op treats those operations as unsupported by that tool.
    skip = {entry.split(":", 1)[0]: set(entry.split(":", 1)[1].split(",")) for entry in args.skip}
    dump = open(args.dump, "a") if args.dump else None
    for name, path in tools.items():
        answers = run(path, requests)
        wrong, unsupported, per_kind = [], {}, {}
        for (q, a), g in zip(cases, answers):
            k = q.split("\t", 1)[0]
            if g == "UNSUPPORTED" or k in skip.get(name, ()):
                unsupported[k] = unsupported.get(k, 0) + 1
                continue
            ok, total = per_kind.get(k, (0, 0))
            per_kind[k] = (ok + (a == g), total + 1)
            if a != g:
                wrong.append((q, a, g))
        bad += len(wrong)
        compared = sum(t for _, t in per_kind.values())
        print(f"{name}: {compared - len(wrong)} of {compared} answers match the reference"
              + (f"; unsupported: {', '.join(f'{k} {v}' for k, v in sorted(unsupported.items()))}" if unsupported else ""))
        print(f"  {name} by kind: " + ", ".join(f"{k} {ok}/{total}" for k, (ok, total) in sorted(per_kind.items())))
        for q, a, g in wrong[: args.show]:
            print(f"  MISMATCH {q!r}: reference {a!r}, {name} {g!r}")
        if dump:
            for q, a, g in wrong:
                dump.write(json.dumps({"tool": name, "seed": args.seed, "request": q, "reference": a, "got": g}, ensure_ascii=False) + "\n")
    if dump:
        dump.close()
    if args.no_chain:
        print("requests by kind (valid, expected errors): " + ", ".join(f"{k} {v[0]}+{v[1]}" for k, v in sorted(kinds.items())))
        sys.exit(1 if bad else 0)

    # Chain: format in one language, parse in the next, at every precision.
    names = list(tools)
    instants = [random_instant(rng) for _ in range(args.n // 10)]
    for i, a in enumerate(names):
        b = names[(i + 1) % len(names)]
        precisions = [rng.randrange(0, 19) for _ in instants]
        stamps = run(tools[a], [f"format\t{rng.choice(['stamp', 'restricted', 'mjd'])}\t{p}\t{ns}"
                                for ns, p in zip(instants, precisions)])
        parsed = run(tools[b], [f"parse\t{s}" for s in stamps])
        wrong = 0
        for ns, p, s, got in zip(instants, precisions, stamps, parsed):
            # start of the named interval: got <= ns < got + 10^-p day + 1 ns
            if got == "ERR" or not (0 <= ns - int(got) and (ns - int(got) - 1) * 10**p < NS) or int(got) != ref.parse(s):
                wrong += 1
                if wrong <= 5:
                    print(f"  CHAIN MISMATCH {a}->{b}: {ns} -> {s!r} -> {got}")
        bad += wrong
        print(f"chain {a} formats -> {b} parses: {len(instants) - wrong} of {len(instants)} agree with the reference")
    print("requests by kind (valid, expected errors): " + ", ".join(f"{k} {v[0]}+{v[1]}" for k, v in sorted(kinds.items())))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
