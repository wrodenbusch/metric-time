#!/usr/bin/env python3
"""Step 3: charts (charts/*.png) and the markdown tables used in report.md (work/tables.md).

Run:  venv/bin/python3 -I scripts/tables_charts.py
"""
import os
import sys
import json
import datetime as dt
from zoneinfo import ZoneInfo
import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.colors import LogNorm, LinearSegmentedColormap
import shapefile
from timezonefinder import TimezoneFinder

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import compute as C

BASE, WORK = C.BASE, C.WORK
CH = os.path.join(BASE, "charts")
os.makedirs(CH, exist_ok=True)
CAND = ["19:00", "22:00", "23:00", "00:00", "12:00"]          # instants tabulated
CAND_LABEL = {"19:00": "19:00 UTC (nearest to people's midnight)", "22:00": "22:00 UTC (fewest awake)",
              "23:00": "23:00 UTC (fewest at work, shallowest cut)", "00:00": "00:00 UTC (today's rule)",
              "12:00": "12:00 UTC (midnight on the antimeridian)"}

# palette (validated default categorical order) and inks
S = ["#2a78d6", "#eb6834", "#1baf7a", "#eda100", "#e87ba4", "#008300", "#6250d6", "#e34948"]
SURF, INK, INK2, MUTED, GRID, AXIS = "#fcfcfb", "#0b0b0b", "#52514e", "#898781", "#e1e0d9", "#c3c2b7"
plt.rcParams.update({"figure.facecolor": SURF, "axes.facecolor": SURF, "savefig.facecolor": SURF,
                     "axes.edgecolor": AXIS, "axes.labelcolor": INK2, "xtick.color": MUTED, "ytick.color": MUTED,
                     "text.color": INK, "axes.grid": True, "grid.color": GRID, "grid.linewidth": 0.8,
                     "axes.spines.top": False, "axes.spines.right": False, "font.size": 11,
                     "axes.titlesize": 13, "axes.titleweight": "bold", "axes.titlelocation": "left",
                     "legend.frameon": False, "lines.linewidth": 2})

res = json.load(open(os.path.join(BASE, "results.json")))
cur = np.load(os.path.join(WORK, "curves.npz"))
cells = np.load(os.path.join(WORK, "cells.npz"))
SUM = res["summary"]["2025"]


def mins(s):
    return int(s[:2]) * 60 + int(s[3:])


def g(key, tag="2025"):
    return cur["%s__%s" % (tag, key)]


# x axis runs 12:00 -> 12:00 so that midnight UTC sits in the middle
XS = np.arange(1440)
ORDER = (XS + 720) % 1440


def time_axis(ax):
    ax.set_xlim(0, 1440)
    ticks = np.arange(0, 1441, 120)
    ax.set_xticks(ticks)
    ax.set_xticklabels(["%02d" % (((t + 720) // 60) % 24) for t in ticks])
    ax.set_xlabel("Instant of the worldwide date change (UTC hour)")
    ax.axvline(720, color=INK, lw=1.2, ls=(0, (4, 3)), zorder=1)
    ax.axvline(0.5, color=MUTED, lw=1.2, ls=(0, (1, 2)), zorder=1)
    ax.axvline(1439.5, color=MUTED, lw=1.2, ls=(0, (1, 2)), zorder=1)


def annotate_refs(ax, y):
    ax.text(726, y, "midnight UTC\n(today's rule)", color=INK, fontsize=9, va="top")
    ax.text(8, y, "12:00 UTC\n(antimeridian\nmidnight)", color=INK2, fontsize=9, va="top")


def curve_plot(fname, title, series, ylabel, pct=True, sub=None, ymax=None, legend_loc=None, offsets=None):
    """series: list of (key, label, color, sense, linestyle)"""
    fig, ax = plt.subplots(figsize=(11, 5.6))
    k = 100.0 if pct else 1.0
    top = 0
    for n, (key, label, col, sense, ls) in enumerate(series):
        y = g(key) * k
        ax.plot(XS, y[ORDER], color=col, ls=ls, label=label)
        top = max(top, y.max())
        if sense:
            y10 = y[::10]
            i = int(np.argmin(y10) if sense == "min" else np.argmax(y10)) * 10
            ax.plot([(i - 720) % 1440], [y[i]], "o", ms=9, color=col, mec=SURF, mew=2, zorder=5)
            ax.annotate("%s UTC\n%s" % (C.hhmm(i), ("%.0f%%" % y[i]) if pct else ("%.1f h" % y[i])),
                        ((i - 720) % 1440, y[i]), textcoords="offset points",
                        xytext=offsets[n] if offsets else (0, -30 if sense == "min" else 12),
                        ha="center", fontsize=9, color=INK2)
    time_axis(ax)
    ymax = ymax or top * 1.12
    ax.set_ylim(-0.09 * ymax if any(s[3] == "min" for s in series) else 0, ymax)
    ax.set_ylabel(ylabel)
    if pct:
        ax.set_yticks(range(0, 101, 20))
    annotate_refs(ax, ymax * 0.99)
    ax.set_title(title, pad=28 if sub else 10)
    if sub:
        ax.text(0, 1.02, sub, transform=ax.transAxes, color=INK2, fontsize=10, va="bottom")
    fig.tight_layout()
    if len(series) > 1:
        fig.subplots_adjust(bottom=0.2 + 0.02 * (len(series) > 4))
        fig.legend(*ax.get_legend_handles_labels(), loc="lower center", ncol=2 if len(series) < 5 else 3, fontsize=9.5)
    fig.savefig(os.path.join(CH, fname), dpi=140)
    plt.close(fig)


def charts():
    curve_plot("01_shares_by_instant.png", "Who is caught mid-day by the date change, for each possible instant",
               [("awake_07_23_clock", "Awake (07:00-23:00 on their legal clock)", S[0], "min", "-"),
                ("awake_smooth_clock", "Awake (smooth model, assumed spread of bedtimes)", S[6], "min", "-"),
                ("sun_up", "Sun above the horizon (annual mean)", S[3], "min", "-"),
                ("work_09_17_clock", "In working hours (09:00-17:00 legal clock)", S[1], "min", "-")],
               "Share of world population (%)", sub="Lower is better. Dots mark the best instant on each measure.",
               ymax=128, offsets=[(40, -26), (-52, 14), (-34, -28), (0, -30)])
    curve_plot("02_gap_to_solar_events.png", "How far the date change falls from each person's midnight, sunrise and sunset",
               [("gap_solar_midnight_mean_abs_h", "Local solar midnight", S[0], "min", "-"),
                ("gap_sunrise_mean_abs_h", "Local sunrise", S[3], "min", "-"),
                ("gap_sunset_mean_abs_h", "Local sunset", S[1], "min", "-")],
               "Population-weighted mean gap (hours)", pct=False,
               sub="Mean absolute gap, averaged over the year. 6 h is what a random instant gives.", ymax=10.5)
    curve_plot("03_split_depth.png", "How deep into the waking day the date change cuts",
               [("split_depth_h_clock", "Waking day 07:00-23:00 (legal clock)", S[0], "min", "-"),
                ("split_depth_smooth_h_clock", "Smooth model (assumed spread of wake and bed times)", S[6], "min", "-"),
                ("split_depth_0622_h_clock", "Early risers: 06:00-22:00", S[2], None, (0, (5, 2))),
                ("split_depth_0824_h_clock", "Late risers: 08:00-24:00", S[1], None, (0, (5, 2)))],
               "Mean hours from the change to the nearer end\nof the waking day (0 if asleep)", pct=False,
               sub="0 = everyone asleep; 8 = everyone at mid-day. Lower is better.", ymax=6.8,
               offsets=[(0, -32), (0, 12), None, None])
    curve_plot("04_sun_up_by_season.png", "Share of people in daylight at the instant, by season",
               [("sun_up", "Annual mean", INK, "min", "-"),
                ("sun_up_mar_equinox", "20 March", S[2], None, "-"),
                ("sun_up_jun_solstice", "21 June", S[3], None, "-"),
                ("sun_up_sep_equinox", "23 September", S[6], None, "-"),
                ("sun_up_dec_solstice", "21 December", S[0], None, "-")],
               "Share of world population with the sun up (%)", ymax=128,
               sub="Most people live north of the equator, so June lengthens the world's day and December shortens it.")
    curve_plot("05_solar_vs_legal_clock.png", "Does it matter whether people follow the sun or their legal clock?",
               [("awake_07_23_clock", "Awake, legal clock time", S[0], "min", "-"),
                ("awake_07_23_solar", "Awake, local solar time", S[0], "min", (0, (5, 2))),
                ("work_09_17_clock", "Working hours, legal clock time", S[1], "min", "-"),
                ("work_09_17_solar", "Working hours, local solar time", S[1], "min", (0, (5, 2)))],
               "Share of world population (%)", ymax=128, offsets=[(-40, -8), (44, 14), (-30, -30), (40, -30)],
               sub="Legal clocks run ahead of the sun for most people (China, western Europe, summer time), "
                   "which moves the best instant about 40 minutes earlier.")
    # future populations
    fig, ax = plt.subplots(figsize=(11, 5.6))
    for tag, col in (("2025", S[0]), ("2050", S[2]), ("2100", S[1])):
        y = g("awake_07_23_clock", tag) * 100
        ax.plot(XS, y[ORDER], color=col, label="%s population" % tag)
        ax.plot([720], [y[0]], "o", ms=9, color=col, mec=SURF, mew=2, zorder=5)
        ax.annotate("%.0f%%" % y[0], (720, y[0]), textcoords="offset points", xytext=(10, -3), fontsize=9.5, color=INK2)
    time_axis(ax); ax.set_ylim(0, 128); ax.set_yticks(range(0, 101, 20)); ax.set_ylabel("Share of world population awake (%)")
    annotate_refs(ax, 126)
    ax.set_title("Midnight UTC gets better as population shifts toward Africa", pad=28)
    ax.text(0, 1.02, "Awake = 07:00-23:00 legal clock. Country totals scaled to the UN medium projection; "
            "dots show the value at midnight UTC.", transform=ax.transAxes, color=INK2, fontsize=10, va="bottom")
    fig.tight_layout(); fig.subplots_adjust(bottom=0.2)
    fig.legend(*ax.get_legend_handles_labels(), loc="lower center", ncol=3, fontsize=9.5)
    fig.savefig(os.path.join(CH, "06_future_population.png"), dpi=140); plt.close(fig)

    longitude_chart()
    world_map()


def longitude_chart():
    """Population by longitude with the sleeping band at two instants."""
    lon, w = cells["lon"], cells["pop"]
    edges = np.arange(-180, 181, 5)
    h, _ = np.histogram(lon, bins=edges, weights=w)
    fig, axes = plt.subplots(2, 1, figsize=(11, 7.6), sharex=True)
    for ax, inst in zip(axes, ("00:00", "23:00")):
        t = mins(inst) / 60.0
        # local mean solar time at longitude L is t + L/15; asleep where it lies in 23..07
        for L0 in np.arange(-180, 180, 1.0):
            lst = (t + (L0 + 0.5) / 15.0) % 24
            if lst >= 23 or lst < 7:
                ax.axvspan(L0, L0 + 1, color="#cde2fb", lw=0, zorder=0)
            if 9 <= lst < 17:
                ax.axvspan(L0, L0 + 1, color="#fbe3d3", lw=0, zorder=0)
        ax.bar(edges[:-1] + 2.5, h / 1e6, width=4.4, color=S[0], zorder=3)
        ax.set_ylabel("People per 5 degrees\nof longitude (millions)")
        ax.set_title("Date change at %s UTC" % inst)
        ax.set_ylim(0, h.max() / 1e6 * 1.3)
        top = ax.secondary_xaxis("top", functions=(lambda x: x, lambda x: x))
        tk = np.arange(-180, 181, 30)
        top.set_xticks(tk); top.set_xticklabels(["%02d:00" % int((t + x / 15.0) % 24) for x in tk], fontsize=9)
        top.tick_params(colors=MUTED)
        ax.grid(axis="x", visible=False)
        mid = ((0 - t) * 15 + 180) % 360 - 180      # longitude where it is solar midnight
        ax.text(((3 - t) * 15 + 180) % 360 - 180, h.max() / 1e6 * 1.2, "night-time band\n(23:00-07:00 by the sun)",
                ha="center", va="top", fontsize=9, color="#104281")
        ax.text(((13 - t) * 15 + 180) % 360 - 180, h.max() / 1e6 * 1.2, "working-hours band\n(09:00-17:00)",
                ha="center", va="top", fontsize=9, color="#8a3a12")
    axes[1].set_xlabel("Longitude (degrees east). Top scale: local solar time at the instant of the change")
    axes[1].set_xlim(-180, 180); axes[1].set_xticks(np.arange(-180, 181, 30))
    fig.suptitle("Where people live by longitude, against the night at the instant of the date change",
                 x=0.01, ha="left", fontweight="bold", fontsize=13)
    fig.tight_layout(rect=(0, 0, 1, 0.96))
    fig.savefig(os.path.join(CH, "07_longitude_vs_night.png"), dpi=140); plt.close(fig)


def world_map():
    grid = np.load(os.path.join(WORK, "grid025.npy")).astype(float)
    # 1-degree blocks read better at this size
    g1 = grid.reshape(180, 4, 360, 4).sum(axis=(1, 3))
    g1[g1 < 1000] = np.nan
    cmap = LinearSegmentedColormap.from_list("seq", ["#cde2fb", "#5598e7", "#184f95", "#0d366b"])
    sf = shapefile.Reader(os.path.join(BASE, "data/naturalearth/countries/ne_10m_admin_0_countries"))
    outlines = []
    for shp in sf.iterShapes():
        pts = np.array(shp.points)
        parts = list(shp.parts) + [len(pts)]
        for a, b in zip(parts[:-1], parts[1:]):
            if b - a > 60:
                outlines.append(pts[a:b:4])
    fig, axes = plt.subplots(2, 1, figsize=(11, 11.6), layout="constrained")
    lons = np.linspace(-180, 180, 721)
    lats = np.linspace(-90, 90, 361)
    LO, LA = np.meshgrid(lons, lats)
    days = {"21 June": (dt.date(2026, 6, 21), S[3]), "20 March": (dt.date(2026, 3, 20), INK),
            "21 December": (dt.date(2026, 12, 21), S[1])}
    for ax, inst in zip(axes, ("00:00", "23:00")):
        t = mins(inst) / 60.0
        im = ax.pcolormesh(np.arange(-180, 181), np.arange(90, -91, -1), g1, cmap=cmap,
                           norm=LogNorm(1e4, 3e7), zorder=2)
        for o in outlines:
            ax.plot(o[:, 0], o[:, 1], color=MUTED, lw=0.35, zorder=3)
        for label, (d, col) in days.items():
            dec, eot = C.sun_params(d.timetuple().tm_yday)
            ha = np.radians((t + eot / 60.0 - 12) * 15 + LO)
            alt = np.sin(np.radians(LA)) * np.sin(dec) + np.cos(np.radians(LA)) * np.cos(dec) * np.cos(ha)
            if label == "20 March":
                ax.contourf(LO, LA, alt, levels=[-2, np.sin(np.radians(-0.833))], colors=["#0b0b0b"], alpha=0.16, zorder=1)
            cs = ax.contour(LO, LA, alt, levels=[np.sin(np.radians(-0.833))], colors=[col], linewidths=1.8, linestyles="solid", zorder=4)
            ax.plot([], [], color=col, lw=1.8, label=label)
        ax.set_xlim(-180, 180); ax.set_ylim(-60, 78)
        ax.set_xticks(np.arange(-180, 181, 30))
        ax.set_xticklabels(["%02d:00" % int((t + x / 15.0) % 24) for x in np.arange(-180, 181, 30)], fontsize=9)
        ax.set_xlabel("Local solar time at the instant of the change")
        ax.set_yticks([]); ax.grid(False)
        ax.set_title("Date change at %s UTC: grey = night on 20 March" % inst)
        ax.legend(loc="lower left", fontsize=8.5, ncol=3, facecolor=SURF, framealpha=0.9, frameon=True, edgecolor=GRID,
                  title="Sunrise/sunset line on:", title_fontsize=8.5, alignment="left")
    cb = fig.colorbar(im, ax=axes, shrink=0.4, pad=0.01)
    cb.set_label("People per 1-degree cell"); cb.outline.set_visible(False)
    fig.suptitle("Where people live against the day/night line at the instant of the date change",
                 x=0.01, ha="left", fontweight="bold", fontsize=13)
    fig.savefig(os.path.join(CH, "08_world_map_day_night.png"), dpi=140); plt.close(fig)


# ------------------------------------------------------------------------------ tables
def at(key, inst, tag="2025"):
    return float(g(key, tag)[mins(inst)])


def wq(hist_event, inst, q):
    """Quantile of |gap| between instant and event, from the event-time histogram."""
    d = np.abs(((np.arange(1440) - mins(inst) + 720) % 1440) - 720) / 60.0
    o = np.argsort(d)
    cs = np.cumsum(hist_event[o])
    return float(d[o][np.searchsorted(cs, q * cs[-1])])


def local_str(zone, inst, month):
    t = dt.datetime(2026, month, 15, int(inst[:2]), int(inst[3:]), tzinfo=dt.timezone.utc).astimezone(ZoneInfo(zone))
    return t.strftime("%H:%M")


def local_cell(zone, inst):
    a, b = local_str(zone, inst, 1), local_str(zone, inst, 7)
    return a if a == b else "%s / %s" % (a, b)


def tables():
    L = []
    P = lambda s="": L.append(s)
    pct = lambda x: "%.1f%%" % (100 * x)
    hrs = lambda x: "%.2f h" % x

    P("### T1. Optimum under each criterion (2025 population)\n")
    P("| Criterion | Good direction | Best instant (UTC) | Value at best | Within tolerance from-to (UTC) | At 00:00 UTC | At 12:00 UTC | Worst instant (UTC) | Value at worst |")
    P("|---|---|---|---|---|---|---|---|---|")
    rows = [("Sun above horizon, annual mean", "sun_up", 1), ("Sun above horizon, 20 Mar", "sun_up_mar_equinox", 1),
            ("Sun above horizon, 21 Jun", "sun_up_jun_solstice", 1), ("Sun above horizon, 23 Sep", "sun_up_sep_equinox", 1),
            ("Sun above horizon, 21 Dec", "sun_up_dec_solstice", 1),
            ("Awake 07-23, solar time", "awake_07_23_solar", 1), ("Awake 07-23, legal clock", "awake_07_23_clock", 1),
            ("Awake 06-22, legal clock", "awake_06_22_clock", 1), ("Awake 08-24, legal clock", "awake_08_24_clock", 1),
            ("Awake, smooth model, legal clock", "awake_smooth_clock", 1),
            ("Working hours 09-17, solar time", "work_09_17_solar", 1), ("Working hours 09-17, legal clock", "work_09_17_clock", 1),
            ("Depth of cut into waking day 07-23, legal clock", "split_depth_h_clock", 0),
            ("Depth of cut, smooth model, legal clock", "split_depth_smooth_h_clock", 0),
            ("Depth of cut, waking day 06-22", "split_depth_0622_h_clock", 0),
            ("Depth of cut, waking day 08-24", "split_depth_0824_h_clock", 0),
            ("Mean gap to local solar midnight", "gap_solar_midnight_mean_abs_h", 0),
            ("Mean gap to legal-clock midnight", "gap_clock_midnight_mean_abs_h", 0),
            ("Mean gap to local sunrise", "gap_sunrise_mean_abs_h", 0), ("Mean gap to local sunset", "gap_sunset_mean_abs_h", 0),
            ("Within 2 h of solar midnight", "gap_solar_midnight_within_2h", 1),
            ("Within 2 h of sunrise", "gap_sunrise_within_2h", 1), ("Within 2 h of sunset", "gap_sunset_within_2h", 1)]
    for label, key, is_pct in rows:
        v = SUM[key]; f = pct if is_pct else hrs
        tol = ("1 point" if is_pct else "0.1 h")
        P("| %s | %s | %s | %s | %s-%s (%.1f h wide, %s) | %s | %s | %s | %s |" % (
            label, "lower" if v["sense"] == "min" else "higher", v["best_utc"], f(v["best_value"]),
            v["plateau_from_utc"], v["plateau_to_utc"], v["plateau_width_h"], tol,
            f(v["at_00utc"]), f(v["at_12utc"]), v["worst_utc"], f(v["worst_value"])))
    P()
    P("### T2. Every criterion at the candidate instants (2025 population)\n")
    P("| Measure | " + " | ".join(c + " UTC" for c in CAND) + " |")
    P("|---|" + "---|" * len(CAND))
    for label, key, is_pct in rows:
        f = pct if is_pct else hrs
        P("| %s | " % label + " | ".join(f(at(key, c)) for c in CAND) + " |")
    P()
    P("### T3. Distribution of the gap between the change and each person's solar events (annual, 2025 population)\n")
    P("| Event | Instant (UTC) | Mean gap | Median gap | 90th percentile | Within 1 h | Within 2 h | Within 3 h |")
    P("|---|---|---|---|---|---|---|---|")
    for ev, hk, name in (("solar_midnight", "solar_mid", "Solar midnight"), ("sunrise", "sunrise", "Sunrise"), ("sunset", "sunset", "Sunset")):
        hh = g("hist_" + hk)
        for c in CAND:
            P("| %s | %s | %s | %s | %s | %s | %s | %s |" % (
                name, c, hrs(at("gap_%s_mean_abs_h" % ev, c)), hrs(wq(hh, c, 0.5)), hrs(wq(hh, c, 0.9)),
                pct(at("gap_%s_within_1h" % ev, c)), pct(at("gap_%s_within_2h" % ev, c)), pct(at("gap_%s_within_3h" % ev, c))))
    P()
    P("### T4. Share of each continent awake (07:00-23:00 legal clock) at the candidate instants\n")
    P("| Continent | Population 2025 (millions) | " + " | ".join(c + " UTC" for c in CAND) + " |")
    P("|---|---|" + "---|" * len(CAND))
    for cn in C.CONTINENTS:
        P("| %s | %.0f | " % (cn, res["continent_population"]["2025"][cn] / 1e6)
          + " | ".join(pct(at("awake_clock_" + cn.replace(" ", "_"), c)) for c in CAND) + " |")
    P()

    tf = TimezoneFinder(in_memory=True)
    P("### T5. Local time of the change at each continent's population-weighted centre\n")
    P("Legal clock time (January / July where summer time makes them differ); solar time in brackets.\n")
    P("| Centre of | Lat, lon | Time zone there | " + " | ".join(c + " UTC" for c in CAND) + " |")
    P("|---|---|---|" + "---|" * len(CAND))
    for cn, v in res["centres"]["2025"].items():
        z = tf.timezone_at(lng=v["lon"], lat=v["lat"])
        cellsx = []
        for c in CAND:
            sol = (mins(c) / 60.0 + v["lon"] / 15.0) % 24
            cellsx.append("%s (%s)" % (local_cell(z, c), C.hhmm(sol * 60)))
        P("| %s | %.1f, %.1f | %s | " % (cn, v["lat"], v["lon"], z) + " | ".join(cellsx) + " |")
    P()
    P("Centres under projected populations: " + "; ".join(
        "%s world centre %.1f, %.1f" % (t, res["centres"][t]["World"]["lat"], res["centres"][t]["World"]["lon"])
        for t in ("2025", "2050", "2100")) + ".\n")

    # cities
    sf = shapefile.Reader(os.path.join(BASE, "data/naturalearth/places/ne_10m_populated_places"), encoding="utf-8")
    f = [x[0] for x in sf.fields[1:]]
    recs = [dict(zip(f, r)) for r in sf.iterRecords()]
    recs.sort(key=lambda r: -float(r["POP_MAX"]))
    P("### T6. Local legal clock time of the change in the 40 largest urban areas\n")
    P("Ranked by Natural Earth's urban-agglomeration estimate (POP_MAX). One time means no summer time; "
      "two means January / July.\n")
    P("| # | Urban area | Country | Population (millions) | " + " | ".join(c + " UTC" for c in CAND) + " |")
    P("|---|---|---|---|" + "---|" * len(CAND))
    for i, r in enumerate(recs[:40], 1):
        z = tf.timezone_at(lng=float(r["LONGITUDE"]), lat=float(r["LATITUDE"]))
        P("| %d | %s | %s | %.1f | " % (i, r["NAME"], r["ADM0NAME"], float(r["POP_MAX"]) / 1e6)
          + " | ".join(local_cell(z, c) for c in CAND) + " |")
    P()
    P("### T7. Sensitivity to future population (UN WPP 2024 medium variant, country totals)\n")
    P("| Measure | Population | Best instant (UTC) | Value at best | At 00:00 UTC | At 23:00 UTC | At 22:00 UTC | At 12:00 UTC |")
    P("|---|---|---|---|---|---|---|---|")
    for label, key, is_pct in [rows[0], rows[6], rows[9], rows[11], rows[12], rows[13], rows[16], rows[18]]:
        fmt = pct if is_pct else hrs
        for tag in ("2025", "2050", "2100"):
            v = res["summary"][tag][key]
            P("| %s | %s | %s | %s | %s | %s | %s | %s |" % (label, tag, v["best_utc"], fmt(v["best_value"]),
              fmt(v["at_00utc"]), fmt(at(key, "23:00", tag)), fmt(at(key, "22:00", tag)), fmt(v["at_12utc"])))
    P()
    P("| Continent | 2025 (millions) | 2050 | 2100 |"); P("|---|---|---|---|")
    for cn in C.CONTINENTS:
        P("| %s | " % cn + " | ".join("%.0f" % (res["continent_population"][t][cn] / 1e6) for t in ("2025", "2050", "2100")) + " |")
    P()
    open(os.path.join(WORK, "tables.md"), "w").write("\n".join(L))
    print("\n".join(L))


if __name__ == "__main__":
    tables()
    charts()
