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
    kind = rng.randrange(5)
    if kind == 0:
        ns = rng.randrange(1_700_000_000 * 10**9, 1_900_000_000 * 10**9)
    elif kind == 1:
        ns = rng.randrange(-220_000 * 10**15, 565_000 * 10**15)   # the vectors' span
    elif kind == 2:
        ns = rng.choice([0, -ref.MJD_UNIX_EPOCH * NS, -(2**63), 2**63 - 1]) + rng.randrange(-3 * NS, 3 * NS)
    elif kind == 3:
        y = rng.randrange(-10_000, 30_000)
        ns = ref.year_start(y) * NS + rng.randrange(-2 * NS, 2 * NS)  # around a year boundary
    else:
        ns = rng.randrange(MIN_NS, MAX_NS + 1)
    snap = rng.randrange(5)
    if snap == 0:
        ns -= ns % NS
    elif snap == 1:
        ns = ns - ns % NS + NS - 1
    elif snap == 2:
        ns -= ns % 10**9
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
            p = rng.randrange(0, 19) if rng.randrange(20) else rng.choice([19, 25, 0, 1, 2])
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
    for name, path in tools.items():
        answers = run(path, requests)
        wrong = [(q, a, g) for (q, a), g in zip(cases, answers) if a != g]
        bad += len(wrong)
        print(f"{name}: {len(cases) - len(wrong)} of {len(cases)} answers match the reference")
        for q, a, g in wrong[:10]:
            print(f"  MISMATCH {q!r}: reference {a!r}, {name} {g!r}")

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
