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


def native_cases(rng, n):
    """`native` requests: unix_ns -> the platform's main native instant type -> back -> stamp at 18
    digits. The expected answer depends on the tool's native resolution and range (--native), so
    the case carries None and is filled in per tool by native_expect."""
    special = [0, -1, 1, -(2**63), 2**63 - 1, -(2**63) + 1, 2**63 - 2]
    for y in (-271821, -9999, -1, 0, 1, 1000, 1677, 1678, 1969, 1970, 2026, 2261, 2262, 9999, 10000, 275760, 294276, 294277, -290308, -290307):
        special += [ref.year_start(y) * NS, ref.year_start(y) * NS - 1]
    for e in (8_640_000_000_000_000 * 10**6, 9223372036854775807 * 10**3, 31556889864403199 * 10**9 + 999_999_999,
              -31557014167219200 * 10**9, 253402300799 * 10**9 + 999_999_999, -62135596800 * 10**9, -62167219200 * 10**9):
        special += [s * e + d for d in (-1001, -1, 0, 1, 1000) for s in (1, -1)]
    cases = []
    for i in range(n):
        if i < len(special):
            ns = special[i]
        else:
            k = rng.randrange(4)
            ns = random_instant(rng) if k == 0 else rng.randrange(-62_200_000_000 * 10**9, 253_500_000_000 * 10**9) if k == 1 \
                else rng.randrange(-(2**63), 2**63) if k == 2 else rng.randrange(-10**9, 10**9)
            snap = rng.randrange(4)
            if snap == 0:
                ns -= ns % 1000
            elif snap == 1:
                ns -= ns % 1_000_000
        cases.append((f"native\t{max(MIN_NS, min(MAX_NS, ns))}", None))
    return cases


def native_expect(ns, spec):
    """spec 'RES:MIN:MAX': resolution in ns, the native type's first and last representable unix_ns.
    A conversion to a coarser type floors (toward minus infinity)."""
    res, lo, hi = (int(x) for x in spec.split(":"))
    if not lo <= ns <= hi:
        return "ERR"
    return ref.format_stamp(ns - ns % res, 18)


def edge_cases():
    """A fixed corpus of hand-picked hard cases, run in addition to the random ones: every form and
    precision at the int64 and calendar edges, and parser inputs that strict parsing must reject."""
    cases = []
    i63 = 2**63
    instants = [0, -1, 1, -i63, -i63 + 1, i63 - 1, i63 - 2, MIN_NS, MAX_NS, -ref.MJD_UNIX_EPOCH * NS, -ref.MJD_UNIX_EPOCH * NS - 1]
    for y in (-10000, -9999, -1, 0, 1, 1677, 1678, 1969, 1970, 2026, 2261, 2262, 9999, 10000, 999_999_999, -999_999_999):
        start = ref.year_start(y) * NS
        instants += [start, start - 1, start + NS - 1, start + 363 * NS, start + ref.year_length(y) * NS - 1]
        if ref.is_long_year(y):
            instants += [start + 364 * NS, start + 370 * NS + NS // 2]
    instants = [ns for ns in instants if MIN_NS <= ns <= MAX_NS]
    for ns in instants:
        for name, (fn, low) in FORMS.items():
            for p in (0, 1, 3, 5, 11, 12, 13, 14, 17, 18):
                want = fn(ns, p) if p >= low else "ERR"
                cases.append((f"format\t{name}\t{p}\t{ns}", want))
                if name in ("stamp", "restricted", "mjd") and want != "ERR":
                    cases.append((f"parse\t{want}", in_range(expect(ref.parse, want))))
                if name == "url" and want != "ERR":
                    cases.append((f"parseurl\t{want}", in_range(expect(ref.parse_url, want))))
                if name == "time" and want != "ERR":
                    cases.append((f"time\t{want}", expect(ref.parse_time, want)))
        cases.append((f"fields\t{ns}", fields_line(ns)))
        for years in (1, -1, 400, -400, 5, 0):
            for mode in ("clamp", "error"):
                cases.append((f"plusyears\t{ns}\t{years}\t{mode}", expect(plus_years, ns, years, mode)))
    bad_stamps = ["-0000@000", "+2026@346", "02026@346", "2026@346.", "2026@346.1234567890123456789", " 2026@346",
                  "2026@346 ", "2026 @346", "2026@0346", "2026@34", "2025@364", "2026@371", "2026@-01", "026@346",
                  "\uff12\uff10\uff12\uff16@346", "2026@346.\uff15", "2026\uff20346", "2026@346,5", "2026@346.5emt",
                  "2026EMT346", "2026Emt346", "2026emt346", "2026emt346.5", "mjd-0", "mjd-0.0", "mjd01", "mjd0", "mjd0.5",
                  "MJD  1", "MJD 1", "MJD1", "Mjd1", "mjd 1", "mjd1.", "mjd.5", "mjd-0.750", "mjd1.1234567890123456789",
                  "2026%40346", "2026%40346.5", "2026%4o346", "2026%2540346", "2026@@346", "@346.534", "2026@346.534@",
                  "10000@000", "010000@000", "-10000@000", "-00001@000", "-0001@000", "0000@000", "9999@363",
                  "999999999@000", "-999999999@000", "1000000000@000", "-1000000000@000", ""]
    for s in bad_stamps:
        cases.append((f"parse\t{s}", in_range(expect(ref.parse, s))))
        cases.append((f"parseurl\t{s}", in_range(expect(ref.parse_url, s))))
    for s in ["000emt", "999emt", "999.999999999999999emt", "999.9999999999999999emt", "534 EMT", "534.12 EMT",
              "534 emt", "534EMT", "53emt", "5340emt", "-534emt", " 534emt", "534emt ", "534.emt", "534.12emt",
              "\uff15\uff13\uff14emt", "534  EMT", "534 Emt", "1000emt", "534.0emt", ""]:
        cases.append((f"time\t{s}", expect(ref.parse_time, s)))
    for d in (0, 1, -1, i63 - 1, -i63, -i63 + 1, NS - 1, NS, -NS, -NS + 1, 106751 * NS, -106751 * NS - 1):
        for unit in ("d", "md", "ud"):
            for p in (0, 1, 3, 12, 14, 15, 16, 17, 18):
                text = ref.format_duration(d, unit, p)
                cases.append((f"duration\t{unit}\t{p}\t{d}", text))
                back = ref.parse_duration(text)
                cases.append((f"parseduration\t{text}", back if -(2**63) <= back < 2**63 else "ERR"))
    for s in ["-0d", "0d", "00d", "01d", "1.d", ".5d", "1e3d", "1 d", "+1d", "1D", "1\u00b5d", "1\u03bcd", "-0.0d",
              "0.0000000000000000001d", "0.000000000000000001d", "1.5md", "1.5MD", "1.5ud", "-1.5\u00b5d", "d", "-d",
              "106751.991167300645925d", "106751.991167300645926d", "-106751.991167300645926d", "-106751.991167300645927d", ""]:
        back = expect(ref.parse_duration, s)
        cases.append((f"parseduration\t{s}", back if back != "ERR" and -(2**63) <= back < 2**63 else "ERR"))
    for md in (-1, 0, 1, 9, 10, 11, 19, 20, 21, 99, 100, 101, 110, 500, 505, 999, 1000):
        cases.append((f"spoken\t{md}", expect(ref.spoken, md)))
    for y in (-999_999_999, -10000, -1, 0, 1, 1969, 1970, 2026, 2262, 2263, 9999, 10000, 999_999_999):
        cases.append((f"yearinfo\t{y}", f"{ref.year_start(y)} {ref.year_length(y)}"))
        for d in (-1, 0, 363, 364, 370, 371):
            for t in (-1, 0, NS - 1, NS):
                cases.append((f"fromfields\t{y}\t{d}\t{t}", in_range(expect(ref.to_unix_ns, y, d, t))))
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
    ap.add_argument("--no-edges", action="store_true", help="leave out the fixed corpus of hand-picked edge cases")
    ap.add_argument("--native", action="append", default=[], metavar="NAME:RES:MIN:MAX",
                    help="the tool's native instant type: resolution in ns and first/last unix_ns it holds; tools without one skip `native`")
    ap.add_argument("--native-n", type=int, default=None, help="number of `native` requests (default n/10)")
    ap.add_argument("tools", nargs="+", metavar="NAME=PATH")
    args = ap.parse_args()
    tools = dict(t.split("=", 1) for t in args.tools)  # PATH may be a whole command line
    rng = random.Random(args.seed)
    cases = build(rng, args.n) + ([] if args.no_edges else edge_cases())
    # Drawn from their own generator so that adding them does not change the other requests of a seed.
    cases += native_cases(random.Random(args.seed + 1_000_003), args.n // 10 if args.native_n is None else args.native_n)
    natives = {e.split(":", 1)[0]: e.split(":", 1)[1] for e in args.native}
    requests = [q for q, _ in cases]
    kinds = {}
    for q, a in cases:
        k = q.split("\t", 1)[0]
        if a is None:
            continue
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
            if k == "native":
                if name not in natives:
                    continue
                a = native_expect(int(q.split("\t")[1]), natives[name])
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
