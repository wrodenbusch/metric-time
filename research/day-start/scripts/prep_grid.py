#!/usr/bin/env python3
"""Step 1: turn the raw downloads into one compact table of populated grid cells.

Reads (as data only):
  data/ghsl/GHS_POP_E2025_GLOBE_R2023A_4326_30ss_V1_0.tif   population counts, 30 arc-second
  data/naturalearth/countries/ne_10m_admin_0_countries.shp  country polygons
Writes:
  work/cells.npz   one row per populated 0.25-degree cell: population, the
                   population-weighted centroid, time zone, country, continent.

Run:  venv/bin/python3 -I scripts/prep_grid.py
"""
import os
import sys
import json
import numpy as np
import rasterio
from rasterio.windows import Window
import shapefile  # pyshp
from shapely.geometry import shape, Point
from shapely import STRtree, points as shp_points
from timezonefinder import TimezoneFinder

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TIF = os.path.join(BASE, "data/ghsl/GHS_POP_E2025_GLOBE_R2023A_4326_30ss_V1_0.tif")
NE = os.path.join(BASE, "data/naturalearth/countries/ne_10m_admin_0_countries")
OUT = os.path.join(BASE, "work")
os.makedirs(OUT, exist_ok=True)

RES = 0.25
NLAT, NLON = int(180 / RES), int(360 / RES)


def aggregate():
    """Sum the 30-arcsec raster into 0.25-degree cells, keeping pop-weighted centroids."""
    pop = np.zeros((NLAT, NLON))
    slat = np.zeros((NLAT, NLON))
    slon = np.zeros((NLAT, NLON))
    with rasterio.open(TIF) as src:
        print("raster:", src.width, src.height, src.crs, src.transform, "nodata", src.nodata, src.dtypes)
        t = src.transform
        assert abs(t.b) < 1e-12 and abs(t.d) < 1e-12, "raster is rotated"
        lon_c = t.c + t.a * (np.arange(src.width) + 0.5)
        lat_c = t.f + t.e * (np.arange(src.height) + 0.5)
        col_bin = np.clip(np.floor((lon_c + 180.0) / RES).astype(int), 0, NLON - 1)
        row_bin = np.clip(np.floor((90.0 - lat_c) / RES).astype(int), 0, NLAT - 1)
        # boundaries where the target column changes (columns are monotonic)
        cstart = np.flatnonzero(np.r_[True, np.diff(col_bin) != 0])
        cbins = col_bin[cstart]
        raw_total = 0.0
        step = 1200
        for r0 in range(0, src.height, step):
            h = min(step, src.height - r0)
            a = src.read(1, window=Window(0, r0, src.width, h)).astype(np.float64)
            a[~np.isfinite(a)] = 0
            a[a < 0] = 0  # nodata is negative
            raw_total += a.sum()
            ac = np.add.reduceat(a, cstart, axis=1)                    # (h, ncolbins)
            alon = np.add.reduceat(a * lon_c[None, :], cstart, axis=1)
            rb = row_bin[r0:r0 + h]
            np.add.at(pop, (rb[:, None], cbins[None, :]), ac)
            np.add.at(slon, (rb[:, None], cbins[None, :]), alon)
            np.add.at(slat, (rb[:, None], cbins[None, :]), ac * lat_c[r0:r0 + h, None])
        print("raw raster total: %.0f   aggregated total: %.0f" % (raw_total, pop.sum()))
    return pop, slat, slon


def main():
    pop, slat, slon = aggregate()
    rr, cc = np.nonzero(pop > 0)
    p = pop[rr, cc]
    lat = slat[rr, cc] / p
    lon = slon[rr, cc] / p
    print("populated cells:", len(p), " total pop: %.0f" % p.sum())

    # ---- country + continent by point-in-polygon on the centroid -------------
    sf = shapefile.Reader(NE)
    fields = [f[0] for f in sf.fields[1:]]
    geoms, iso, cont, names = [], [], [], []
    for sr in sf.iterShapeRecords():
        rec = dict(zip(fields, sr.record))
        code = rec.get("ISO_A3_EH") or "-99"
        if code == "-99":
            code = rec.get("ADM0_A3")
        geoms.append(shape(sr.shape.__geo_interface__))
        iso.append(str(code))
        cont.append(str(rec.get("CONTINENT")))
        names.append(str(rec.get("NAME")))
    tree = STRtree(geoms)
    pts = shp_points(lon, lat)
    pi, gi = tree.query(pts, predicate="within")
    cidx = np.full(len(p), -1)
    cidx[pi] = gi
    miss = np.flatnonzero(cidx < 0)
    print("cells with no polygon hit: %d (pop %.0f) -> nearest polygon" % (len(miss), p[miss].sum()))
    if len(miss):
        cidx[miss] = tree.nearest(pts[miss])
    iso = np.array(iso)[cidx]
    cont = np.array(cont)[cidx]
    cname = np.array(names)[cidx]

    # ---- legal time zone at the centroid -------------------------------------
    tf = TimezoneFinder(in_memory=True)
    tz = []
    nfall = 0
    for la, lo in zip(lat, lon):
        z = tf.timezone_at_land(lng=float(lo), lat=float(la))
        if z is None:
            z = tf.timezone_at(lng=float(lo), lat=float(la))  # ocean zone Etc/GMT+-N
            nfall += 1
        tz.append(z)
    tz = np.array(tz)
    # Cells that fell in an "ocean" zone: borrow the zone of the nearest land cell
    ocean = np.array([z.startswith("Etc/") for z in tz])
    print("cells resolved to an ocean zone: %d (pop %.0f) -> nearest land cell's zone"
          % (ocean.sum(), p[ocean].sum()))
    if ocean.any():
        land = np.flatnonzero(~ocean)
        ltree = STRtree(shp_points(lon[land], lat[land]))
        near = ltree.nearest(shp_points(lon[ocean], lat[ocean]))
        tz[ocean] = tz[land][near]

    np.savez_compressed(os.path.join(OUT, "cells.npz"), pop=p, lat=lat, lon=lon,
                        row=rr, col=cc, tz=tz, iso=iso, continent=cont, country=cname)
    # coarse grid for the map
    np.save(os.path.join(OUT, "grid025.npy"), pop.astype(np.float32))
    summary = {
        "total_population": float(p.sum()),
        "populated_cells": int(len(p)),
        "by_continent": {k: float(p[cont == k].sum()) for k in sorted(set(cont))},
        "n_timezones": int(len(set(tz))),
    }
    with open(os.path.join(OUT, "prep_summary.json"), "w") as f:
        json.dump(summary, f, indent=1)
    print(json.dumps(summary, indent=1))


if __name__ == "__main__":
    sys.exit(main())
