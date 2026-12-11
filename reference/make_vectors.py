"""Generate vectors/vectors.json from the reference implementation. Deterministic."""
import json, random, sys, os
sys.path.insert(0, os.path.dirname(__file__))
import emt_ref as e
from datetime import datetime, timezone, timedelta

D = e.NS_PER_DAY
rng = random.Random(20261210)

def unix(y, mo, d, h=0, mi=0, s=0, ns=0):
    return (e.days_from_civil(y, mo, d) * 86400 + h * 3600 + mi * 60 + s) * 10**9 + ns

instants = set()
for y in list(range(1965, 2045)) + [1, 2, 4, 400, 1583, 1600, 1752, 1858, 1900, 2100, 2400, 9998, 9999, -1, 0, -44, -400, 10000, 12345]:
    s = e.year_start(y) * D
    for off in (-D, -1, 0, 1, D - 1, D, 363 * D, 364 * D - 1, 364 * D, 370 * D, 371 * D - 1, 371 * D):
        instants.add(s + off)
    for mo, d in ((1, 1), (1, 4), (12, 28), (12, 31), (2, 28), (3, 1), (6, 26)):
        instants.add(unix(y, mo, d)); instants.add(unix(y, mo, d, 12)); instants.add(unix(y, mo, d, 23, 59, 59, 999_999_999))
instants |= {0, -1, 1, unix(2019, 6, 26, 5, 37, 24), unix(2026, 12, 10, 12), unix(2014, 12, 29, 3),
             unix(2016, 12, 31, 23, 59, 59), unix(2027, 5, 20), unix(2038, 1, 19, 3, 14, 7), unix(2038, 1, 19, 3, 14, 8),
             unix(1858, 11, 17), unix(1858, 11, 16, 18), unix(1858, 11, 16), unix(1858, 11, 15, 6)}
for k in range(1000):  # every milliday boundary region of one day, to catch rounding instead of truncation
    instants.add(unix(2026, 12, 10) + k * D // 1000 - 1); instants.add(unix(2026, 12, 10) + k * D // 1000)
for _ in range(1500):
    instants.add(rng.randrange(unix(1600, 1, 1), unix(2500, 1, 1)))
for _ in range(300):
    instants.add(rng.randrange(unix(-5000, 1, 1), unix(20000, 1, 1)))

rows = []
for ns in sorted(instants):
    f = e.from_unix_ns(ns)
    rows.append({
        "unix_ns": str(ns), "week_year": f["week_year"], "day": f["day"], "ns_of_day": str(f["ns_of_day"]),
        "weekday": f["weekday"], "week": f["week"], "quarter": f["quarter"], "leap_week": f["leap_week"],
        "long_year": f["long_year"], "mjd_day": f["mjd_day"],
        "date": e.format_stamp(ns, 0), "stamp3": e.format_stamp(ns, 3), "stamp5": e.format_stamp(ns, 5),
        "stamp9": e.format_stamp(ns, 9), "restricted3": e.format_restricted(ns, 3), "url3": e.format_url(ns, 3),
        "short3": e.format_short(ns, 3), "time3": e.format_time(ns, 3), "time5": e.format_time(ns, 5),
        "clock3": e.format_clock(ns, 3), "clock5": e.format_clock(ns, 5),
        "mjd0": e.format_mjd(ns, 0), "mjd3": e.format_mjd(ns, 3), "mjd5": e.format_mjd(ns, 5),
    })

parse_ok = ["2026@346", "2026@346.5", "2026@346.534", "2026@346.53412", "0000@000", "2026@370.999", "2026@000.000",
            "2019@177.2343", "-0001@000", "-0044@100.25", "10000@000.1", "9999@363.999999999", "2026emt346.534",
            "2026emt346", "mjd61384.534", "MJD 61384.534", "MJD61384.534", "mjd0", "mjd0.5", "mjd-0.75", "mjd-1",
            "mjd-1.25", "mjd40587", "mjd61384", "2026@346.000000000000000001", "2026@346.999999999999999999",
            "2020@370", "2015@364.5", "1970@003"]
parse_bad = ["", "@346.534", "@534", "2026@46", "2026@346.", "2025@364", "2026 @ 346", "2026@346emt", "2026@-01",
             "2026＠346", "2026@371", "2026@3460", "026@346", "02026@346", "-0000@000", "2026@346.5341234567890123456",
             "2026:346.534", "2026-346", "2026@346.534 ", " 2026@346.534", "2026@346,534", "2026@346.5e3", "+2026@346",
             "2026@346.534\n", "2026%40346.534", "2026EMT346", "mjd", "mjd-0", "mjd-0.000", "mjd 61384", "MJD  61384",
             "mjd061384", "Mjd61384", "61384.534", "mjd61384.", "mjd+61384", "534emt", ".534", "2026@346.534Z",
             "2026@346T534", "२०२६@३४६"]
url_ok = ["2026%40346.534", "2026@346.534", "2026%40346"]
time_ok = ["534emt", "534.12emt", "534 EMT", "000emt", "999emt", "999.999999emt", "000.000000000000001emt", "625 EMT", "041.6emt"]
time_bad = ["", "534", "@534", ".534", "53emt", "5340emt", "534.emt", "534EMT", "534 emt", "534  EMT", "534emt ", "1000emt",
            "-534emt", "534,12emt", "53412emt", "534.12 EMT x", "534Emt"]

years = [{"week_year": y, "start_unix_day": e.year_start(y), "length": e.year_length(y)} for y in list(range(-10, 11)) + list(range(1580, 2420)) + [9998, 9999]]
plus = []
for (y, d, n) in [(2026, 346, 1), (2026, 364, 1), (2026, 370, 1), (2026, 370, 6), (2026, 370, -6), (2026, 363, 1), (2020, 365, 12), (2026, 0, -2026), (2026, 100, 400)]:
    ty, td = e.plus_years(y, d, n)
    plus.append({"week_year": y, "day": d, "years": n, "result_week_year": ty, "result_day": td, "clamped": td != d})
dur_ok = ["0d", "1d", "0.0625d", "62.5md", "10ud", "10µd", "-1.5d", "-0d", "0.000000000000000001d", "1000md", "86400000ud",
          "0.001md", "123456789.123456789d", "-62.5md", "1ud", "0.5ud", "7d",
          "1dd", "1cd", "2cd", "10dd", "0.5cd", "-3dd", "100cd", "0.000000000000000001cd", "2.08cd", "1.234dd"]
dur_bad = ["", "1", "d", "1 d", "1.d", ".5d", "01d", "1D", "1Md", "+1d", "1DD", "1Cd", "1dc", "1 cd", "1ddd", "1cdd", "01cd", ".5dd", "1.5", "1,5d", "1d ", " 1d", "1e3d", "1.1234567890123456789d", "--1d", "1µ"]
for s_ in dur_bad:
    try: e.parse_duration(s_)
    except ValueError: continue
    raise SystemExit(f"dur_bad accepted: {s_!r}")
dur_rt = []
for ns in [1, -1, 2, 999, 86_399_999, 123_456_789_012_345, -5_400_000_000_001, 7, 10**18 + 1, -(10**18) - 7] + [rng.randrange(-10**17, 10**17) for _ in range(190)]:
    row = {"ns": str(ns)}
    for unit, p in (("d", 18), ("d", 14), ("md", 15), ("ud", 12), ("d", 6)):
        t = e.format_duration(ns, unit, p); back = e.parse_duration(t)
        assert e.format_duration(back, unit, p) == t and abs(back) <= abs(ns), (ns, unit, p)
        if (unit, p) != ("d", 6): assert back == ns, (ns, unit, p, t, back)
        row[f"{unit}{p}"] = t; row[f"parsed_{unit}{p}"] = str(back)
    dur_rt.append(row)
words_rows = []
for (y_, d_) in [(2026, dd) for dd in range(371)] + [(2025, 0), (2025, 363), (-1, 0), (0, 363), (9999, 100), (2020, 370)]:
    row = {"week_year": y_, "day": d_, **{k: v for k, v in e.labels(y_, d_).items() if k not in ("moon", "day_of_moon")}}
    for st in ("day", "quarter", "season", "year", "week", "display"):
        row[st] = e.words(y_, d_, st)
    words_rows.append(row)
words_bad = ["the 11st Thursday of Q4 2026", "the 14th Thursday of Q4 2026", "leap Thursday 2025", "the 53rd Monday of 2025",
             "thursday of week 50, 2026", "the 11th Thursday of Q5 2026", "The 11th Thursday of Q4 2026", "the 11th  Thursday of Q4 2026",
             "2026 day 46", "2026 day 371", "the 0th Thursday of Q4 2026", "the 11th Thu of Q4 2026", "the 11th Thursday of Q4 02026",
             "the 11th Thursday of Q4 2026 ", "the 11th Thursday of autumn 2026", "Thursday of week 0, 2026", "-0000 day 000"]
for b in words_bad:
    try: e.parse_words(b)
    except ValueError: continue
    raise SystemExit(f"words_bad accepted: {b!r}")
recur = [{"week_year": 2026, "quarter_number": q, "n": n, "iso_weekday": w, "day": e.nth_weekday_of_quarter(2026, q, n, w)}
         for q in (1, 2, 3, 4) for n in (1, 3, 13, -1, -2) for w in (1, 4, 7)]
recur_year = [{"week_year": y_, "n": n_, "iso_weekday": w_, "day": e.nth_weekday_of_year(y_, n_, w_)} for y_ in (2025, 2026) for n_ in (1, 23, 52, -1) for w_ in (1, 3, 7)]
recur_year.append({"week_year": 2026, "n": 53, "iso_weekday": 4, "day": e.nth_weekday_of_year(2026, 53, 4)})
nextq = []
for k in range(60):
    t_ = e.to_unix_ns(2026, (k * 37) % 371) + (k * 7919) % D
    nextq.append({"after_unix_ns": str(t_), "n": 3, "iso_weekday": 1, "next_unix_ns": str(e.next_quarterly(t_, 3, 1))})
# ---- draft 7 (own random stream, so earlier sections stay byte-identical) ----
rng7 = random.Random(20261211)
units = [{"name": n, "symbol": sym, "ns": str(v)} for n, sym, v in e.UNITS]
dur_units = []
for ns in [0, 1, -1, e.CENTIDAY, 2 * e.CENTIDAY, 30 * 60 * 10**9, 3 * 3600 * 10**9, e.DECIDAY - 1, -e.DECIDAY, D, 123_456_789_012_345,
           10**18 + 1] + [rng7.randrange(-10**16, 10**16) for _ in range(40)]:
    row = {"ns": str(ns)}
    for unit, p in (("dd", 0), ("dd", 3), ("dd", 13), ("cd", 0), ("cd", 2), ("cd", 12)):
        t = e.format_duration(ns, unit, p); back = e.parse_duration(t)
        assert e.format_duration(back, unit, p) == t and abs(back) <= abs(ns)
        if p >= 12 and unit == "cd" or p >= 13: assert back == ns, (ns, unit, p)
        row[f"{unit}{p}"] = t; row[f"parsed_{unit}{p}"] = str(back)
    dur_units.append(row)
dw = []
for ns in [0, 1, 50_000_000, e.MICRODAY, e.MILLIDAY, e.MILLIDAY * 2, e.CENTIDAY, 30 * 60 * 10**9, e.CENTIDAY * 2, e.DECIDAY - 1, e.DECIDAY,
           3 * 3600 * 10**9, D - 1, D, 3 * D // 2, 2 * D, 7 * D, -30 * 60 * 10**9, -e.DECIDAY, -D] + [rng7.randrange(-10**15, 10**15) for _ in range(30)]:
    row = {"ns": str(ns), "auto_short": e.duration_words(ns), "auto_formal": e.duration_words(ns, style="formal")}
    for unit, p in (("cd", 0), ("cd", 2), ("dd", 1), ("d", 3), ("md", 0), ("ud", 0)):
        row[f"short_{unit}{p}"] = e.duration_words(ns, unit, "short", p)
        row[f"formal_{unit}{p}"] = e.duration_words(ns, unit, "formal", p)
    for k, v in row.items():
        if k != "ns":
            back = e.parse_duration_words(v); assert abs(back) <= abs(ns), (k, v)
    dw.append(row)
dw_ok = [{"input": t, "ns": str(e.parse_duration_words(t))} for t in
         ["2 centi", "1 centi", "1 deci", "1 milli", "1 micro", "1 day", "2 days", "1 deciday", "2 decidays", "2 centidays",
          "1 centiday", "0.5 days", "1.5 deci", "-1 day", "-2 centi", "0 micro", "0 microdays", "86.4 milli", "1000 millidays"]]
dw_bad = ["", "2", "centi", "2centi", "2 Centi", "2 centis", "2 decis", "1 days", "2 day", "1 decidays", "2 deciday", "-1 days",
          "2  centi", " 2 centi", "2 centi ", "02 centi", "2. centi", ".5 centi", "+2 centi", "2 cd", "2 centidays.", "two centi",
          "1 hour", "2 c"]
for b in dw_bad:
    try: e.parse_duration_words(b)
    except ValueError: continue
    raise SystemExit(f"duration_words_bad accepted: {b!r}")
moons = []
for (y_, d_) in [(2026, dd) for dd in range(371)] + [(2025, 0), (2025, 363), (-1, 0), (0, 363), (9999, 100), (2020, 370)]:
    L = e.labels(y_, d_)
    moons.append({"week_year": y_, "day": d_, "moon": L["moon"], "day_of_moon": L["day_of_moon"], "words": e.words(y_, d_, "moon")})
    assert e.parse_words(moons[-1]["words"]) == (y_, d_)
moons_bad = ["moon 14, day 1, 2026", "moon 0, day 1, 2026", "moon 1, day 29, 2026", "moon 1, day 0, 2026", "moon 01, day 1, 2026",
             "moon 1, day 01, 2026", "Moon 1, day 1, 2026", "moon 1 day 1, 2026", "moon 1, day 1 2026", "moon 1,  day 1, 2026",
             "moon 13, day 11, 02026", "moon 13, day 11, 2026 ", "moon 13 day 11 2026", "2026 moon 13 day 11"]
for b in moons_bad:
    try: e.parse_words(b)
    except ValueError: continue
    raise SystemExit(f"moons_bad accepted: {b!r}")
rt = []
for ns in sorted(rng.sample(sorted(instants), 400)) + [1796906937000000000, 0, -1, 1, unix(1858, 11, 16, 6) + 1, unix(2026, 12, 10) + D - 1, unix(1858, 11, 15, 23, 59, 59, 999_999_999)]:
    row = {"unix_ns": str(ns)}
    for p in (12, 14, 18):
        row[f"stamp{p}"] = e.format_stamp(ns, p); row[f"mjd{p}"] = e.format_mjd(ns, p)
        back = e.parse(row[f"stamp{p}"]); assert e.format_stamp(back, p) == row[f"stamp{p}"]
        backm = e.parse(row[f"mjd{p}"]); assert e.format_mjd(backm, p) == row[f"mjd{p}"]
        if p >= 14: assert back == ns == backm, (ns, p, back, backm)
        row[f"parsed{p}"] = str(back)
    row["time18"] = e.format_time(ns, 18); assert e.parse_time(row["time18"]) == ns % D
    rt.append(row)
durs = []
for ns in [0, 1, 86_400_000_000, 5_400_000_000_000, D, D * 7, -5_400_000_000_000, 86_399_999, 123_456_789_012_345]:
    durs.append({"ns": str(ns), "d3": e.format_duration(ns, "d", 3), "d6": e.format_duration(ns, "d", 6),
                 "md1": e.format_duration(ns, "md", 1), "md0": e.format_duration(ns, "md", 0), "ud0": e.format_duration(ns, "ud", 0)})

out = {
    "spec_version": "1.0-draft7",
    "notes": "All big integers are decimal strings. Fractions are truncated. See SPEC.md.",
    "instants": rows,
    "parse_ok": [{"input": s, "unix_ns": str(e.parse(s))} for s in parse_ok],
    "parse_bad": parse_bad,
    "parse_url_ok": [{"input": s, "unix_ns": str(e.parse_url(s))} for s in url_ok],
    "time_ok": [{"input": s, "ns_of_day": str(e.parse_time(s))} for s in time_ok],
    "time_bad": time_bad,
    "years": years,
    "plus_years": plus,
    "durations": durs,
    "roundtrip": rt,
    "duration_ok": [{"input": x, "ns": str(e.parse_duration(x))} for x in dur_ok],
    "duration_bad": dur_bad,
    "duration_roundtrip": dur_rt,
    "words": words_rows,
    "words_bad": words_bad,
    "recur_quarter": recur,
    "recur_year": recur_year,
    "next_quarterly": nextq,
    "spoken": [{"millidays": k, "text": e.spoken(k)} for k in range(1000)],
    "units": units,
    "duration_units": dur_units,
    "duration_words": dw,
    "duration_words_ok": dw_ok,
    "duration_words_bad": dw_bad,
    "moons": moons,
    "moons_bad": moons_bad,
}
for s in parse_bad:
    try: e.parse(s)
    except ValueError: continue
    raise SystemExit(f"parse_bad accepted: {s!r}")
for s in time_bad:
    try: e.parse_time(s)
    except ValueError: continue
    raise SystemExit(f"time_bad accepted: {s!r}")
# round trips
for r in rows:
    ns = int(r["unix_ns"])
    for k, p in (("stamp3", 3), ("stamp5", 5), ("stamp9", 9), ("mjd3", 3), ("mjd5", 5)):
        back = e.parse(r[k]); unit = D // 10**p
        assert back <= ns < back + unit + 1, (r, k)
        assert (e.format_mjd if k.startswith("mjd") else e.format_stamp)(back, p) == r[k], (r, k)
    assert e.parse(r["restricted3"]) == e.parse(r["stamp3"]) == e.parse_url(r["url3"])
# cross-check against the standard library
for r in rows:
    ns = int(r["unix_ns"]); ud = ns // D
    if e.days_from_civil(1, 1, 1) <= ud <= e.days_from_civil(9999, 12, 31):
        dt = datetime(1970, 1, 1, tzinfo=timezone.utc) + timedelta(days=ud)
        y, w, wd = dt.isocalendar()
        assert (r["week_year"], r["day"], r["weekday"]) == (y, (w - 1) * 7 + wd - 1, wd - 1), r
path = os.path.join(os.path.dirname(__file__), "..", "vectors", "vectors.json")
json.dump(out, open(path, "w"), indent=0, ensure_ascii=False)
print(len(rows), "instants;", os.path.getsize(path) // 1024, "KB")
for k in (unix(2019, 6, 26, 5, 37, 24), unix(2026, 12, 10, 12, 49, 0), -1, unix(1858, 11, 16, 6)):
    r = e.from_unix_ns(k); print(e.format_stamp(k), e.format_time(k), e.format_time(k, 5), e.format_clock(k), e.format_mjd(k, 3), e.format_short(k), e.format_restricted(k, 3), r["weekday"], r["week"], r["quarter"])
print(e.format_duration(5_400_000_000_000, "md", 1), e.format_duration(5_400_000_000_000, "d", 4), sum(e.is_long_year(y) for y in range(2000, 2400)))
