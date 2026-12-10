#!/usr/bin/env python3
"""Checks the Swift driver's `native` answers (EMTInstant -> Foundation Date -> EMTInstant).

A Foundation Date is a binary double of seconds since 2001-01-01, so it has no fixed resolution
and crosscheck.py's --native RES:MIN:MAX model does not apply. This script models the double
exactly instead: EMTInstant.date() is documented to give the nearest Date, computed as
Double(seconds) + Double(nanosecond) / 1e9 (Python floats are the same IEEE doubles with the same
round-to-nearest operations), and EMTInstant(exactly:) is documented to floor that double exactly
to the nanosecond. The expected answer is the reference stamp of that floored instant.

    check_swift_native.py [--n 10000] [--seed 1] [DRIVER]
"""
import argparse
import os
import random
import subprocess
import sys
from fractions import Fraction

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(here, ".."))
import crosscheck  # noqa: E402

ref = crosscheck.ref
REF_DATE = 978_307_200  # Unix seconds of 2001-01-01


def expected(ns):
    unix_day, ns_of_day = divmod(ns, ref.NS_PER_DAY)
    seconds = unix_day * 86_400 + ns_of_day // 10**9 - REF_DATE
    t = float(seconds) + float(ns_of_day % 10**9) / 1e9
    if abs(t) >= 1e17:
        return "ERR", t
    back = (Fraction(t) * 10**9).__floor__() + REF_DATE * 10**9
    return ref.format_stamp(back, 18), back


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--n", type=int, default=10_000)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("driver", nargs="?", default=os.path.join(here, "swift-batch.sh"))
    args = ap.parse_args()
    # The same `native` requests crosscheck.py sends for this seed and n (it uses n/10 of --n).
    lines = [q for q, _ in crosscheck.native_cases(random.Random(args.seed + 1_000_003), args.n)]
    out = subprocess.run([args.driver], input="\n".join(lines) + "\n", capture_output=True, text=True, check=True).stdout.split("\n")[:-1]
    assert len(out) == len(lines)
    bad, worst = 0, 0
    for q, got in zip(lines, out):
        ns = int(q.split("\t")[1])
        want, back = expected(ns)
        if want != "ERR":
            worst = max(worst, abs(back - ns))
        if got != want:
            bad += 1
            if bad <= 10:
                print(f"  MISMATCH {q!r}: model {want!r}, swift {got!r}")
    print(f"swift native: {len(lines) - bad} of {len(lines)} match the exact double model; "
          f"largest |round trip - instant| {worst} ns")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
