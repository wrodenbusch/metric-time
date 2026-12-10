#!/usr/bin/env python3
"""Checks: (1) sunrise/sunset formula against US Naval Observatory almanac values
(fetched 2026-12-10 from aa.usno.navy.mil/api/rstt/oneday), (2) polar handling,
(3) gridded population total against the UN figure.
Run: venv/bin/python3 -I scripts/verify.py"""
import os, sys, json, datetime as dt
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import compute as C

# place, lat, lon, date, utc offset used by almanac, almanac rise, almanac set
ALMANAC = [("Greenwich", 51.48, 0.00, dt.date(2026, 6, 21), 0, "03:43", "20:21"),
           ("Chicago", 41.88, -87.63, dt.date(2026, 12, 21), -6, "07:15", "16:23"),
           ("Nairobi", -1.29, 36.82, dt.date(2026, 3, 20), 3, "06:37", "18:43")]
out = {"almanac": [], "polar": {}}
f = lambda h: "%02d:%02d" % (int(round(h * 60)) // 60 % 24, int(round(h * 60)) % 60)
m = lambda s: int(s[:2]) * 60 + int(s[3:])
for name, la, lo, d, off, r, s in ALMANAC:
    sr, ss = C.sunrise_sunset_utc(la, lo, d)
    sr, ss = (sr + off) % 24, (ss + off) % 24
    row = {"place": name, "date": str(d), "almanac_rise": r, "model_rise": f(sr), "almanac_set": s,
           "model_set": f(ss), "rise_error_min": round(sr * 60 - m(r), 1), "set_error_min": round(ss * 60 - m(s), 1)}
    out["almanac"].append(row); print(row)
for label, d in (("Tromso 69.65N on 21 Dec", dt.date(2026, 12, 21)), ("Tromso 69.65N on 21 Jun", dt.date(2026, 6, 21))):
    dec, _ = C.sun_params(d.timetuple().tm_yday)
    h, c = C.half_day_hours(np.array([69.65]), dec)
    out["polar"][label] = {"daylight_hours": float(2 * h[0]), "state": "polar night" if c[0] > 1 else "polar day" if c[0] < -1 else "normal"}
print(out["polar"])
res = json.load(open(os.path.join(C.BASE, "results.json")))
g, u = res["meta"]["population_total_grid"], res["meta"]["un_wpp2024_world_2025"]
out["population"] = {"grid_total": g, "un_wpp2024_2025": u, "difference_pct": 100 * (g / u - 1)}
print(out["population"])
json.dump(out, open(os.path.join(C.WORK, "verify.json"), "w"), indent=1)
