#!/usr/bin/env python3
# SPDX-License-Identifier: MIT OR Apache-2.0
"""Flatten vectors/vectors.json into a tab-separated text file for the C test harness.

Usage: vectors_to_txt.py VECTORS_JSON REFERENCE_DIR OUT_TXT [FUZZ_CASES [SEED]]

The output is a build artefact: it is regenerated at test time and never committed.
Strings that may hold anything (parser inputs) are written as 'x' + hex of their UTF-8.

With FUZZ_CASES > 0 it also appends differential-fuzz lines: mutated inputs together with
what the reference implementation (reference/emt_ref.py) says about each of them.
"""
import json
import random
import sys

INSTANT_STRINGS = ["date", "stamp3", "stamp5", "stamp9", "restricted3", "url3", "short3",
                   "time3", "time5", "clock3", "clock5", "mjd0", "mjd3", "mjd5"]
C_WEEK_YEAR_MAX = 999_999_999
WORD_STYLES = ["day", "quarter", "season", "year", "week", "display"]
DU_KEYS = ["dd0", "parsed_dd0", "dd3", "parsed_dd3", "dd13", "parsed_dd13", "cd0", "parsed_cd0", "cd2", "parsed_cd2",
           "cd12", "parsed_cd12"]
DW_KEYS = ["auto_short", "auto_formal", "short_cd0", "formal_cd0", "short_cd2", "formal_cd2", "short_dd1", "formal_dd1",
           "short_d3", "formal_d3", "short_md0", "formal_md0", "short_ud0", "formal_ud0"]


def hx(s):
    return "x" + s.encode("utf-8", "surrogatepass").hex()


def main():
    vectors_path, ref_dir, out_path = sys.argv[1:4]
    fuzz_cases = int(sys.argv[4]) if len(sys.argv) > 4 else 0
    seed = int(sys.argv[5]) if len(sys.argv) > 5 else 20261210
    v = json.load(open(vectors_path, encoding="utf-8"))
    out = []
    for r in v["instants"]:
        out.append("\t".join(["I", r["unix_ns"], str(r["week_year"]), str(r["day"]), r["ns_of_day"],
                              str(r["weekday"]), str(r["week"]), str(r["quarter"]),
                              str(int(r["leap_week"])), str(int(r["long_year"])), str(r["mjd_day"])]
                             + [r[k] for k in INSTANT_STRINGS]))
    for r in v["parse_ok"]:
        out.append(f"P\t{hx(r['input'])}\t{r['unix_ns']}")
    for s in v["parse_bad"]:
        out.append(f"B\t{hx(s)}")
    for r in v["parse_url_ok"]:
        out.append(f"U\t{hx(r['input'])}\t{r['unix_ns']}")
    for r in v["time_ok"]:
        out.append(f"T\t{hx(r['input'])}\t{r['ns_of_day']}")
    for s in v["time_bad"]:
        out.append(f"X\t{hx(s)}")
    for r in v["years"]:
        out.append(f"Y\t{r['week_year']}\t{r['start_unix_day']}\t{r['length']}")
    for r in v["plus_years"]:
        out.append("\t".join(["A"] + [str(int(r[k])) for k in
                                      ("week_year", "day", "years", "result_week_year", "result_day", "clamped")]))
    for r in v["durations"]:
        out.append("\t".join(["D", r["ns"], r["d3"], r["d6"], r["md1"], r["md0"], r["ud0"]]))

    for r in v["roundtrip"]:
        out.append("\t".join(["R", r["unix_ns"]] + [r[k] for k in ("stamp12", "mjd12", "parsed12", "stamp14", "mjd14",
                                                               "parsed14", "stamp18", "mjd18", "parsed18", "time18")]))
    for r in v["duration_ok"]:
        out.append(f"G\t{hx(r['input'])}\t{r['ns']}")
    for s in v["duration_bad"]:
        out.append(f"H\t{hx(s)}")
    for r in v["duration_roundtrip"]:
        out.append("\t".join(["Q", r["ns"]] + [r[k] for k in ("d18", "parsed_d18", "d14", "parsed_d14", "md15",
                                                              "parsed_md15", "ud12", "parsed_ud12", "d6", "parsed_d6")]))
    for r in v["spoken"]:
        out.append(f"S\t{r['millidays']}\t{r['text']}")

    # draft 6: weeks, quarters and dates in words; recurrences
    for r in v["words"]:
        out.append("\t".join(["W", str(r["week_year"]), str(r["day_number"] if "day_number" in r else int(r["day"].split()[-1])),
                              str(r["iso_week"]), str(r["iso_weekday"]), str(r["quarter_number"] or 0),
                              str(r["week_of_quarter"] or 0), r["weekday_name"], str(int(r["leap_week"]))]
                             + [hx(r[k]) for k in WORD_STYLES]))
    for s in v["words_bad"]:
        out.append(f"V\t{hx(s)}")
    for r in v["recur_quarter"]:
        out.append("\t".join(["K"] + [str(r[k]) for k in ("week_year", "quarter_number", "n", "iso_weekday", "day")]))
    for r in v["recur_year"]:
        out.append("\t".join(["Z"] + [str(r[k]) for k in ("week_year", "n", "iso_weekday", "day")]))
    for r in v["next_quarterly"]:
        out.append("\t".join(["N"] + [str(r[k]) for k in ("after_unix_ns", "n", "iso_weekday", "next_unix_ns")]))

    # draft 7: units of duration, durations in words, moons
    for r in v["units"]:
        out.append(f"u\t{r['name']}\t{r['symbol']}\t{r['ns']}")
    for r in v["duration_units"]:
        out.append("\t".join(["e", r["ns"]] + [r[k] for k in DU_KEYS]))
    for r in v["duration_words"]:
        out.append("\t".join(["o", r["ns"]] + [hx(r[k]) for k in DW_KEYS]))
    for r in v["duration_words_ok"]:
        out.append(f"g\t{hx(r['input'])}\t{r['ns']}")
    for s in v["duration_words_bad"]:
        out.append(f"h\t{hx(s)}")
    for r in v["moons"]:
        out.append("\t".join(["m", str(r["week_year"]), str(r["day"]), str(r["moon"] or 0), str(r["day_of_moon"] or 0), hx(r["words"])]))
    for s in v["moons_bad"]:
        out.append(f"n\t{hx(s)}")

    if fuzz_cases:
        sys.path.insert(0, ref_dir)
        import emt_ref
        rng = random.Random(seed)
        seeds = ([r["input"] for r in v["parse_ok"]] + v["parse_bad"] + v["time_bad"] + v["duration_bad"]
                 + [r["input"] for r in v["duration_ok"]] + [r[k] for r in v["roundtrip"][::8] for k in ("stamp14", "mjd18", "time18")]
                 + [r[k] for r in v["duration_roundtrip"][::8] for k in ("d18", "md15", "ud12")]
                 + [r["input"] for r in v["parse_url_ok"]] + [r["input"] for r in v["time_ok"]])
        for r in rng.sample(v["instants"], 200):
            seeds += [r[k] for k in INSTANT_STRINGS]
        alphabet = "0123456789" * 3 + "@.-+ emtEMTjdJD%40\n\tµ＠x"

        def mutate(s):
            s = list(s)
            for _ in range(rng.choice((1, 1, 1, 2, 3))):
                op = rng.randrange(4)
                pos = rng.randrange(len(s) + 1)
                if op == 0:
                    s.insert(pos, rng.choice(alphabet))
                elif op == 1 and s:
                    del s[min(pos, len(s) - 1)]
                elif op == 2 and s:
                    s[min(pos, len(s) - 1)] = rng.choice(alphabet)
                elif s:
                    a = min(pos, len(s) - 1)
                    s[a:a + 1] = s[a:a + 1] * 2
            return "".join(s)

        def structured():
            kind = rng.randrange(3)
            digs = lambda n: "".join(rng.choice("0123456789") for _ in range(n))
            frac = rng.choice(["", "", "." + digs(rng.choice((1, 2, 3, 5, 9, 11, 12, 13, 17, 18, 19)))])
            if kind == 0:
                return (rng.choice(["", "", "", "-"]) + digs(rng.choice((3, 4, 4, 4, 4, 5, 6, 9, 10, 13)))
                        + rng.choice(["@", "@", "emt", "%40"]) + rng.choice(["0", "3", "36", "37"]).ljust(3, rng.choice("0123456789"))
                        + frac)
            if kind == 1:
                return (rng.choice(["mjd", "MJD", "MJD "]) + rng.choice(["", "", "-"])
                        + digs(rng.choice((1, 2, 5, 6, 8, 11, 12, 13))).lstrip("0" if rng.random() < .8 else "") + frac)
            if kind == 2 and rng.random() < 0.5:
                return (rng.choice(["", "", "-"]) + digs(rng.choice((1, 1, 2, 4, 6, 9, 12))).lstrip("0" if rng.random() < .8 else "")
                        + frac + rng.choice(["d", "md", "ud", "µd", "d", "md", "D", "dd", "cd", "ddd", "c"]))
            return digs(3) + frac[:16] + rng.choice(["emt", " EMT", "emt", "EMT"])

        def classify(fn, s, is_time=False):
            try:
                ns = fn(s)
            except ValueError:
                return "E"
            if is_time:
                return f"O\t0\t{ns}"
            f = emt_ref.from_unix_ns(ns)
            if abs(f["week_year"]) > C_WEEK_YEAR_MAX:
                return "R"
            return f"O\t{ns // emt_ref.NS_PER_DAY}\t{f['ns_of_day']}"

        for _ in range(fuzz_cases):
            s = structured() if rng.random() < 0.4 else mutate(rng.choice(seeds))
            out.append(f"F\t{hx(s)}\tp\t{classify(emt_ref.parse, s)}")
            out.append(f"F\t{hx(s)}\tu\t{classify(emt_ref.parse_url, s)}")
            out.append(f"F\t{hx(s)}\tt\t{classify(emt_ref.parse_time, s, True)}")
            try:
                d = emt_ref.parse_duration(s)
                out.append(f"F\t{hx(s)}\td\t" + (f"O\t0\t{d}" if -2**63 <= d < 2**63 else "R"))
            except ValueError:
                out.append(f"F\t{hx(s)}\td\tE")

        # dates in words: mutated official forms, and what the reference's parse_words says
        wseeds = [r[k] for r in v["words"] for k in WORD_STYLES[:5]] + v["words_bad"]
        walpha = "0123456789 -,.thsnrdQ" + "MondayTuesdayWintrAutumFallSpg" + "leapofweekmoon" + "centimillimicrodecidays"

        def wmutate(s):
            s = list(s)
            for _ in range(rng.choice((1, 1, 2, 3))):
                op = rng.randrange(4)
                pos = rng.randrange(len(s) + 1)
                if op == 0:
                    s.insert(pos, rng.choice(walpha))
                elif op == 1 and s:
                    del s[min(pos, len(s) - 1)]
                elif op == 2 and s:
                    s[min(pos, len(s) - 1)] = rng.choice(walpha)
                elif s:
                    a = min(pos, len(s) - 1)
                    s[a:a + 1] = s[a:a + 1] * 2
            return "".join(s)

        dseeds = [r["input"] for r in v["duration_words_ok"]] + v["duration_words_bad"] + [
            r[k] for r in v["duration_words"] for k in DW_KEYS]
        for _ in range(fuzz_cases // 8):
            s = wmutate(rng.choice(dseeds))
            try:
                d = emt_ref.parse_duration_words(s)
                res = f"O\t0\t{d}" if -2**63 <= d < 2**63 else "R"
            except ValueError:
                res = "E"
            out.append(f"F\t{hx(s)}\tx\t{res}")

        wseeds += [r["words"] for r in v["moons"]] + v["moons_bad"]
        for _ in range(fuzz_cases // 4):
            s = wmutate(rng.choice(wseeds))
            try:
                y, d = emt_ref.parse_words(s)
                res = "R" if abs(y) > C_WEEK_YEAR_MAX else f"O\t{y}\t{d}"
            except ValueError:
                res = "E"
            out.append(f"F\t{hx(s)}\tw\t{res}")

    with open(out_path, "w", encoding="ascii") as fh:
        fh.write("\n".join(out) + "\n")


if __name__ == "__main__":
    main()
