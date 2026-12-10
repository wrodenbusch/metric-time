#!/usr/bin/env python3
"""Step 2: score every candidate instant for the worldwide date change.

Input : work/cells.npz (from prep_grid.py), data/wpp/WPP2024_TotalPopulationBySex.csv.gz
Output: results.json  (10-minute curves + summary), work/curves.npz (1-minute curves)

Every candidate instant is a UTC time of day.  All curves are computed at
1-minute resolution and thinned to 10 minutes for results.json.

Run:  venv/bin/python3 -I scripts/compute.py
"""
import os
import json
import datetime as dt
from zoneinfo import ZoneInfo
import numpy as np
import pandas as pd

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORK = os.path.join(BASE, "work")
WPP = os.path.join(BASE, "data/wpp/WPP2024_TotalPopulationBySex.csv.gz")
YEAR = 2026
NB = 1440  # one-minute bins
DAYS = [dt.date(YEAR, 1, 1) + dt.timedelta(days=i) for i in range(365)]
SEASON_DAYS = {"mar_equinox": dt.date(YEAR, 3, 20), "jun_solstice": dt.date(YEAR, 6, 21),
               "sep_equinox": dt.date(YEAR, 9, 23), "dec_solstice": dt.date(YEAR, 12, 21)}
CONTINENTS = ["Asia", "Africa", "Europe", "North America", "South America", "Oceania"]


# ----------------------------------------------------------------------------- sun
def sun_params(doy):
    """NOAA / Spencer (1971) series. doy = 1..365, evaluated at 12:00 UTC.
    Returns (declination in radians, equation of time in minutes)."""
    g = 2 * np.pi / 365.0 * (doy - 1)
    eot = 229.18 * (0.000075 + 0.001868 * np.cos(g) - 0.032077 * np.sin(g)
                    - 0.014615 * np.cos(2 * g) - 0.040849 * np.sin(2 * g))
    dec = (0.006918 - 0.399912 * np.cos(g) + 0.070257 * np.sin(g)
           - 0.006758 * np.cos(2 * g) + 0.000907 * np.sin(2 * g)
           - 0.002697 * np.cos(3 * g) + 0.00148 * np.sin(3 * g))
    return dec, eot


def half_day_hours(lat_deg, dec, alt_deg=-0.833):
    """Half the length of daylight, in hours. 0 = sun never rises (polar night),
    12 = never sets (polar day). -0.833 deg = standard refraction + solar radius."""
    phi = np.radians(lat_deg)
    c = (np.sin(np.radians(alt_deg)) - np.sin(phi) * np.sin(dec)) / (np.cos(phi) * np.cos(dec))
    h = np.degrees(np.arccos(np.clip(c, -1, 1))) / 15.0
    return h, c  # c > 1 polar night, c < -1 polar day


def sunrise_sunset_utc(lat, lon, date):
    """Convenience for the almanac check: returns (sunrise, sunset) in UTC hours."""
    dec, eot = sun_params(date.timetuple().tm_yday)
    h, _ = half_day_hours(np.array([lat]), dec)
    noon = 12 - lon / 15.0 - eot / 60.0
    return float(noon - h[0]), float(noon + h[0])


# ------------------------------------------------------------------- building blocks
def hist(hours, w):
    """Population histogram of an event's UTC time of day, 1-minute bins."""
    b = np.floor(np.mod(hours, 24.0) * 60.0).astype(np.int64) % NB
    return np.bincount(b, weights=w, minlength=NB)


def interval_share(start_hours, length_hours, w):
    """Population inside [start, start+length) for every UTC minute of the day."""
    s = np.floor(np.mod(start_hours, 24.0) * 60.0).astype(np.int64) % NB
    L = np.rint(length_hours * 60.0).astype(np.int64)
    full = L >= NB
    L = np.where(full, 0, L)
    e = s + L
    diff = np.bincount(s, weights=w * (L > 0), minlength=NB) - np.bincount(e % NB, weights=w * (L > 0), minlength=NB)
    wrap = np.sum(w[(e >= NB) & (L > 0)])
    return np.cumsum(diff) + wrap + np.sum(w[full])


_IDX = (np.arange(NB)[:, None] - np.arange(NB)[None, :]) % NB  # [instant, event] -> minutes after event


def apply_kernel(h, k):
    """h[b] = population whose reference event (e.g. local midnight) falls at UTC minute b.
    k[c] = score for a person c minutes after that event.  Returns score per UTC minute."""
    return k[_IDX] @ h


def kernels():
    c = np.arange(NB) / 60.0  # local time of day, hours after local midnight
    circ = np.minimum(c, 24 - c)
    K = {}
    K["awake_07_23"] = ((c >= 7) & (c < 23)).astype(float)
    K["awake_06_22"] = ((c >= 6) & (c < 22)).astype(float)
    K["awake_08_24"] = (c >= 8).astype(float)
    K["work_09_17"] = ((c >= 9) & (c < 17)).astype(float)
    # how deep into the waking day the cut falls: hours to the nearer end of the waking day
    K["split_depth_h"] = np.where((c >= 7) & (c < 23), np.minimum(c - 7, 23 - c), 0.0)
    # smooth, assumed (not measured) awake curve: wake time ~ N(06:45, 1h), bedtime ~ N(23:15, 1h10)
    from math import erf, sqrt
    Phi = np.vectorize(lambda x: 0.5 * (1 + erf(x / sqrt(2))))
    cc = np.where(c < 3.0, c + 24, c)  # treat 00:00-03:00 as late evening
    K["awake_smooth"] = Phi((cc - 6.75) / 1.0) * (1 - Phi((cc - 23.25) / 1.17))
    K["split_depth_0622_h"] = np.where((c >= 6) & (c < 22), np.minimum(c - 6, 22 - c), 0.0)
    K["split_depth_0824_h"] = np.where(c >= 8, np.minimum(c - 8, 24 - c), 0.0)
    # same idea with the assumed spread of wake and bed times: E[max(0, min(c - wake, bed - c))]
    rng = np.random.default_rng(0)
    wake = rng.normal(6.75, 1.0, 4000)
    bed = rng.normal(23.25, 1.17, 4000)
    K["split_depth_smooth_h"] = np.array([np.maximum(0, np.minimum(x - wake, bed - x)).mean() for x in cc])
    K["absgap_h"] = circ
    K["within_1h"] = (circ <= 1).astype(float)
    K["within_2h"] = (circ <= 2).astype(float)
    K["within_3h"] = (circ <= 3).astype(float)
    return K


# -------------------------------------------------------------------------- compute
def tz_offsets(zones):
    """UTC offset in hours of every zone at 12:00 UTC on every day of YEAR."""
    out = np.zeros((len(zones), len(DAYS)))
    for i, z in enumerate(zones):
        zi = ZoneInfo(z)
        for j, d in enumerate(DAYS):
            t = dt.datetime(d.year, d.month, d.day, 12, tzinfo=dt.timezone.utc).astimezone(zi)
            out[i, j] = t.utcoffset().total_seconds() / 3600.0
    return out


def compute(cells, w, zones, zidx, offs, want_continents=True):
    lat, lon = cells["lat"], cells["lon"]
    W = w.sum()
    K = kernels()
    H = {k: np.zeros(NB) for k in ("solar_mid", "sunrise", "sunset", "clock_mid")}
    sunup_days = np.zeros((len(DAYS), NB))
    polar = 0.0
    for j, d in enumerate(DAYS):
        dec, eot = sun_params(d.timetuple().tm_yday)
        mid = -lon / 15.0 - eot / 60.0           # UTC hour of local (apparent) solar midnight
        h, c = half_day_hours(lat, dec)
        ok = (c > -1) & (c < 1)
        polar += w[~ok].sum()
        H["solar_mid"] += hist(mid, w)
        H["sunrise"] += hist((mid + 12 - h)[ok], w[ok])
        H["sunset"] += hist((mid + 12 + h)[ok], w[ok])
        sunup_days[j] = interval_share(mid + 12 - h, 2 * h, w)
    nd = len(DAYS)
    # legal clock: population by the UTC minute at which their wall clock reads 00:00
    wz = np.bincount(zidx, weights=w, minlength=len(zones))
    for j in range(nd):
        H["clock_mid"] += hist(-offs[:, j], wz)

    out = {}
    out["sun_up"] = sunup_days.mean(0) / W
    for name, d in SEASON_DAYS.items():
        out["sun_up_" + name] = sunup_days[(d - DAYS[0]).days] / W
    hs, hc = H["solar_mid"] / nd / W, H["clock_mid"] / nd / W
    for k in ("awake_07_23", "awake_06_22", "awake_08_24", "work_09_17", "split_depth_h", "awake_smooth",
              "split_depth_0622_h", "split_depth_0824_h", "split_depth_smooth_h"):
        out[k + "_solar"] = apply_kernel(hs, K[k])
        out[k + "_clock"] = apply_kernel(hc, K[k])
    for ev, key in (("solar_mid", "solar_midnight"), ("clock_mid", "clock_midnight"),
                    ("sunrise", "sunrise"), ("sunset", "sunset")):
        hh = H[ev] / H[ev].sum()
        out["gap_" + key + "_mean_abs_h"] = apply_kernel(hh, K["absgap_h"])
        for n in (1, 2, 3):
            out["gap_%s_within_%dh" % (key, n)] = apply_kernel(hh, K["within_%dh" % n])
    extra = {"polar_person_day_share": polar / (W * nd),
             "hist": {k: (v / v.sum()) for k, v in H.items()}}
    if want_continents:
        cont = cells["continent"]
        per = {}
        for cn in CONTINENTS:
            m = cont == cn
            wzc = np.bincount(zidx[m], weights=w[m], minlength=len(zones))
            hcc = np.zeros(NB)
            for j in range(nd):
                hcc += hist(-offs[:, j], wzc)
            hcc /= hcc.sum()
            per[cn] = apply_kernel(hcc, K["awake_07_23"])
            out["awake_clock_" + cn.replace(" ", "_")] = per[cn]
    return out, extra


def hhmm(minute):
    minute = int(round(minute)) % NB
    return "%02d:%02d" % (minute // 60, minute % 60)


def summarise(curve, sense, tol):
    """Optimum of a curve (10-minute grid), how wide the near-optimum plateau is,
    and the value at midnight UTC and at 12:00 UTC."""
    c10 = curve[::10]
    i = int(np.argmin(c10) if sense == "min" else np.argmax(c10))
    best = float(c10[i])
    worst = float(c10.max() if sense == "min" else c10.min())
    near = np.abs(c10 - best) <= tol
    # contiguous run around the optimum (circular)
    n = len(c10)
    lo = hi = 0
    while lo < n - 1 and near[(i - lo - 1) % n]:
        lo += 1
    while hi < n - 1 and near[(i + hi + 1) % n]:
        hi += 1
    return {"sense": sense, "best_utc": hhmm(i * 10), "best_value": best,
            "worst_utc": hhmm(int(np.argmax(c10) if sense == "min" else np.argmin(c10)) * 10),
            "worst_value": worst,
            "plateau_tolerance": tol, "plateau_from_utc": hhmm((i - lo) * 10 % NB),
            "plateau_to_utc": hhmm((i + hi) * 10 % NB), "plateau_width_h": (lo + hi) / 6.0,
            "at_00utc": float(c10[0]), "at_12utc": float(c10[72]),
            "daily_mean": float(c10.mean())}


SENSE = {  # criterion -> (direction that is "good" if the change should fall in people's night, plateau tolerance)
    "sun_up": ("min", 0.01), "sun_up_mar_equinox": ("min", 0.01), "sun_up_jun_solstice": ("min", 0.01),
    "sun_up_sep_equinox": ("min", 0.01), "sun_up_dec_solstice": ("min", 0.01),
    "awake_07_23_solar": ("min", 0.01), "awake_07_23_clock": ("min", 0.01),
    "awake_06_22_solar": ("min", 0.01), "awake_06_22_clock": ("min", 0.01),
    "awake_08_24_solar": ("min", 0.01), "awake_08_24_clock": ("min", 0.01),
    "awake_smooth_solar": ("min", 0.01), "awake_smooth_clock": ("min", 0.01),
    "work_09_17_solar": ("min", 0.01), "work_09_17_clock": ("min", 0.01),
    "split_depth_h_solar": ("min", 0.1), "split_depth_h_clock": ("min", 0.1),
    "gap_solar_midnight_mean_abs_h": ("min", 0.1), "gap_clock_midnight_mean_abs_h": ("min", 0.1),
    "gap_sunrise_mean_abs_h": ("min", 0.1), "gap_sunset_mean_abs_h": ("min", 0.1),
    "gap_solar_midnight_within_2h": ("max", 0.01), "gap_clock_midnight_within_2h": ("max", 0.01),
    "gap_sunrise_within_2h": ("max", 0.01), "gap_sunset_within_2h": ("max", 0.01),
    "split_depth_0622_h_clock": ("min", 0.1), "split_depth_0824_h_clock": ("min", 0.1),
    "split_depth_smooth_h_clock": ("min", 0.1), "split_depth_smooth_h_solar": ("min", 0.1),
}


def load_wpp():
    df = pd.read_csv(WPP, usecols=["ISO3_code", "LocTypeName", "Location", "Variant", "Time", "PopTotal"],
                     low_memory=False)
    df = df[(df["Variant"] == "Medium") & df["Time"].isin([2025, 2050, 2100])]
    world = df[df["Location"] == "World"].set_index("Time")["PopTotal"] * 1e3
    c = df[df["ISO3_code"].notna()].pivot_table(index="ISO3_code", columns="Time", values="PopTotal") * 1e3
    return c, world


def main():
    z = np.load(os.path.join(WORK, "cells.npz"), allow_pickle=False)
    cells = {k: z[k] for k in z.files}
    w0 = cells["pop"].astype(float)
    zones, zidx = np.unique(cells["tz"], return_inverse=True)
    zones = [str(s) for s in zones]
    offs = tz_offsets(zones)

    # ---- future weights: scale each cell by its country's UN medium-variant growth
    wpp, world = load_wpp()
    alias = {"SOL": "SOM", "CYN": "CYP", "KOS": "XKX", "SDS": "SSD", "PSX": "PSE", "SAH": "ESH",
             "KAS": "IND", "CNM": "CYP", "ESB": "CYP", "WSB": "CYP", "USG": "CUB", "BJN": "COL",
             "SER": "COL", "SPI": "CHN", "PGA": "CHN", "KAB": "KAZ", "IOA": "AUS", "ATC": "AUS",
             "CSI": "AUS", "CLP": "FRA", "ALD": "FIN", "BLM": "BLM", "MAF": "MAF", "SXM": "SXM"}
    iso = np.array([alias.get(s, s) for s in cells["iso"]])
    weights = {"2025": w0}
    notes = {}
    for yr in (2050, 2100):
        ratio = (wpp[yr] / wpp[2025]).to_dict()
        world_ratio = float(world[yr] / world[2025])
        r = np.array([ratio.get(s, np.nan) for s in iso])
        unmatched = np.isnan(r)
        notes[str(yr)] = {"unmatched_population_share_2025": float(w0[unmatched].sum() / w0.sum()),
                          "unmatched_codes": sorted(set(iso[unmatched]))[:40],
                          "un_world_ratio": world_ratio}
        r[unmatched] = world_ratio
        weights[str(yr)] = w0 * r
        notes[str(yr)]["scaled_total"] = float(weights[str(yr)].sum())
        notes[str(yr)]["un_world_total"] = float(world[yr])

    res = {"meta": {"year_for_solar_and_tz_rules": YEAR, "grid": "0.25 degree, GHS-POP R2023A epoch 2025",
                    "population_total_grid": float(w0.sum()), "un_wpp2024_world_2025": float(world[2025]),
                    "instants": [hhmm(m) for m in range(0, NB, 10)], "future_scaling": notes},
           "curves": {}, "summary": {}, "continent_population": {}}
    npz = {}
    for tag, w in weights.items():
        out, extra = compute(cells, w, zones, zidx, offs)
        res["curves"][tag] = {k: [round(float(x), 5) for x in v[::10]] for k, v in out.items()}
        res["summary"][tag] = {k: summarise(out[k], *SENSE[k]) for k in SENSE}
        res["summary"][tag]["polar_person_day_share"] = extra["polar_person_day_share"]
        res["continent_population"][tag] = {c: float(w[cells["continent"] == c].sum()) for c in CONTINENTS}
        for k, v in out.items():
            npz["%s__%s" % (tag, k)] = v
        for k, v in extra["hist"].items():
            npz["%s__hist_%s" % (tag, k)] = v
        # population-weighted centre (3-D mean projected back to the sphere)
        la, lo = np.radians(cells["lat"]), np.radians(cells["lon"])
        cen = {}
        for cn in ["World"] + CONTINENTS:
            m = np.ones(len(w), bool) if cn == "World" else cells["continent"] == cn
            x = np.sum(w[m] * np.cos(la[m]) * np.cos(lo[m])); y = np.sum(w[m] * np.cos(la[m]) * np.sin(lo[m]))
            zz = np.sum(w[m] * np.sin(la[m]))
            cen[cn] = {"lat": float(np.degrees(np.arctan2(zz, np.hypot(x, y)))),
                       "lon": float(np.degrees(np.arctan2(y, x))),
                       "population": float(w[m].sum())}
        res.setdefault("centres", {})[tag] = cen
    with open(os.path.join(BASE, "results.json"), "w") as f:
        json.dump(res, f, indent=1)
    np.savez_compressed(os.path.join(WORK, "curves.npz"), **npz)

    s = res["summary"]["2025"]
    print("grid total %.4g  UN 2025 %.4g" % (w0.sum(), world[2025]))
    for k in SENSE:
        v = s[k]
        print("%-34s best %s %.3f | plateau %s-%s (%.1fh) | 00UTC %.3f | 12UTC %.3f | worst %s %.3f" % (
            k, v["best_utc"], v["best_value"], v["plateau_from_utc"], v["plateau_to_utc"], v["plateau_width_h"],
            v["at_00utc"], v["at_12utc"], v["worst_utc"], v["worst_value"]))
    for yr in ("2050", "2100"):
        print(yr, notes[yr])
        for k in ("awake_07_23_clock", "sun_up", "work_09_17_clock", "gap_solar_midnight_mean_abs_h"):
            v = res["summary"][yr][k]
            print("   %-32s best %s %.3f | 00UTC %.3f | 12UTC %.3f" % (k, v["best_utc"], v["best_value"], v["at_00utc"], v["at_12utc"]))


if __name__ == "__main__":
    main()
