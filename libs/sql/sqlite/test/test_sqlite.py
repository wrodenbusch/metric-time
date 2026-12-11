#!/usr/bin/env python3
"""Tests libs/sql/sqlite/emt.sql against the whole of vectors/vectors.json.

    python3 libs/sql/sqlite/test/test_sqlite.py

Uses the sqlite3 module of the Python standard library and an in-memory database.
Rows whose unix_ns does not fit a 64-bit integer cannot be stored in SQLite; they are
counted and reported, never silently dropped.
"""
import importlib.util
import json
import os
import sqlite3
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
VECTORS = os.environ.get("EMT_VECTORS", os.path.join(ROOT, "vectors", "vectors.json"))
COLUMNS = ["week_year", "day", "ns_of_day", "weekday", "week", "quarter", "leap_week", "long_year", "mjd_day",
           "date", "stamp3", "stamp5", "stamp9", "restricted3", "url3", "short3", "time3", "time5",
           "clock3", "clock5", "mjd0", "mjd3", "mjd5"]
LABELS = ["iso_week", "iso_weekday", "quarter_number", "week_of_quarter", "weekday_name", "moon", "day_of_moon"]
WORDS = {"words_day": "day", "words_quarter": "quarter", "words_season": "season", "words_year": "year",
         "words_week": "week", "words_display": "display"}


def load_reference():
    spec = importlib.util.spec_from_file_location("emt_ref", os.path.join(ROOT, "reference", "emt_ref.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def main():
    with open(VECTORS, encoding="utf-8") as fh:
        doc = json.load(fh)
    assert doc["spec_version"] == "1.0-draft7", doc["spec_version"]
    rows = doc["instants"]
    assert len(rows) == 6576, len(rows)
    assert len(doc["words"]) == 377, len(doc["words"])
    ref = load_reference()

    db = sqlite3.connect(":memory:")
    with open(os.path.join(HERE, "..", "emt.sql"), encoding="utf-8") as fh:
        db.executescript(fh.read())          # installing before emt_source exists must work
    db.execute("CREATE TABLE events (id INTEGER PRIMARY KEY, created_ns INTEGER NOT NULL)")
    db.execute("CREATE VIEW emt_source AS SELECT id, created_ns AS unix_ns FROM events")

    fits, skipped = [], 0
    for n, r in enumerate(rows):
        if -2**63 <= int(r["unix_ns"]) < 2**63:
            fits.append((n, int(r["unix_ns"])))
        else:
            skipped += 1
    db.executemany("INSERT INTO events VALUES (?, ?)", fits)

    got = {row[0]: row for row in db.execute("SELECT id, unix_ns, " + ", ".join(COLUMNS) + " FROM emt_view")}
    assert len(got) == len(fits), (len(got), len(fits))
    bad = 0
    for n, ns in fits:
        want = rows[n]
        row = got[n]
        assert row[1] == ns
        for col, value in zip(COLUMNS, row[2:]):
            expect = want[col]
            if col == "ns_of_day":
                expect = int(expect)
            elif col in ("leap_week", "long_year"):
                expect = int(expect)
            if value != expect or type(value) is not type(expect):
                bad += 1
                if bad <= 20:
                    print(f"MISMATCH unix_ns={ns} {col}: got {value!r}, expected {expect!r}")
    # draft 6 labels on every instants row that fits, against the reference's labels()
    label_rows = 0
    for n, ns in fits:
        want = ref.labels(rows[n]["week_year"], rows[n]["day"])
        lab = db.execute("SELECT " + ", ".join(LABELS) + " FROM emt_view WHERE id = ?", (n,)).fetchone()
        label_rows += 1
        for col, value in zip(LABELS, lab):
            if value != want[col]:
                bad += 1
                if bad <= 20:
                    print(f"MISMATCH unix_ns={ns} {col}: got {value!r}, expected {want[col]!r}")
    # derived columns that the vectors do not carry
    for stamp5, restricted5, url5 in db.execute("SELECT stamp5, restricted5, url5 FROM emt_view"):
        if restricted5 != stamp5.replace("@", "emt") or url5 != stamp5.replace("@", "%40"):
            bad += 1
    # draft 6 words section: every row whose day start fits a 64-bit integer
    db.execute("CREATE TABLE words_src (id INTEGER PRIMARY KEY, unix_ns INTEGER NOT NULL)")
    words_fit, words_skipped = [], 0
    for n, w in enumerate(doc["words"]):
        ns = (ref.year_start(w["week_year"]) + int(w["day"][-3:])) * ref.NS_PER_DAY
        if -2**63 <= ns < 2**63:
            words_fit.append((n, ns))
        else:
            words_skipped += 1
    db.executemany("INSERT INTO words_src VALUES (?, ?)", words_fit)
    db.execute("DROP VIEW emt_source")
    db.execute("CREATE VIEW emt_source AS SELECT id, unix_ns FROM words_src")
    cols = ["week_year", "day", "leap_week"] + LABELS[:5] + list(WORDS)
    got_w = {r[0]: r[1:] for r in db.execute("SELECT id, " + ", ".join(cols) + " FROM emt_view")}
    assert len(got_w) == len(words_fit), (len(got_w), len(words_fit))
    for n, ns in words_fit:
        w = doc["words"][n]
        want = [w["week_year"], int(w["day"][-3:]), int(w["leap_week"])] + [w[c] for c in LABELS[:5]] + [w[v] for v in WORDS.values()]
        for col, value, expect in zip(cols, got_w[n], want):
            if value != expect:
                bad += 1
                if bad <= 20:
                    print(f"MISMATCH words row {n} {col}: got {value!r}, expected {expect!r}")
    # draft 7 moons section: labels and the moon words form, same 64-bit limit
    db.execute("CREATE TABLE moons_src (id INTEGER PRIMARY KEY, unix_ns INTEGER NOT NULL)")
    moons_fit, moons_skipped = [], 0
    for n, m in enumerate(doc["moons"]):
        ns = (ref.year_start(m["week_year"]) + m["day"]) * ref.NS_PER_DAY
        if -2**63 <= ns < 2**63:
            moons_fit.append((n, ns))
        else:
            moons_skipped += 1
    db.executemany("INSERT INTO moons_src VALUES (?, ?)", moons_fit)
    db.execute("DROP VIEW emt_source")
    db.execute("CREATE VIEW emt_source AS SELECT id, unix_ns FROM moons_src")
    got_m = {r[0]: r[1:] for r in db.execute("SELECT id, week_year, day, moon, day_of_moon, words_moon FROM emt_view")}
    assert len(got_m) == len(moons_fit)
    for n, ns in moons_fit:
        m = doc["moons"][n]
        want = (m["week_year"], m["day"], m["moon"], m["day_of_moon"], m["words"])
        if got_m[n] != want:
            bad += 1
            if bad <= 20:
                print(f"MISMATCH moons row {n}: got {got_m[n]!r}, expected {want!r}")
    # draft 7 units table
    units = [(u["name"], u["symbol"], int(u["ns"])) for u in doc["units"]]
    if len(units) != 5 or sorted(db.execute("SELECT name, symbol, ns FROM emt_units")) != sorted(units):
        bad += 1
        print("MISMATCH emt_units does not equal the units section")
    # a REAL is never treated as an instant
    db.execute("CREATE TABLE reals (id INTEGER PRIMARY KEY, created_ns)")
    db.execute("INSERT INTO reals VALUES (1, 1.5e18)")
    db.execute("DROP VIEW emt_source")
    db.execute("CREATE VIEW emt_source AS SELECT id, created_ns AS unix_ns FROM reals")
    if db.execute("SELECT count(*) FROM emt_view").fetchone()[0] != 0:
        bad += 1
        print("MISMATCH a floating-point unix_ns was accepted")

    print(f"sqlite {sqlite3.sqlite_version}: {len(fits)} rows x {len(COLUMNS)} columns checked, "
          f"{skipped} rows skipped (unix_ns outside 64-bit integers); draft 6 labels ({len(LABELS)} columns) on "
          f"{label_rows} instants rows; words: {len(words_fit)} of {len(doc['words'])} rows x {len(cols)} columns "
          f"checked, {words_skipped} skipped (week-years -1, 0 and 9999 lie outside 64-bit nanoseconds); moons: {len(moons_fit)} of "
          f"{len(doc['moons'])} rows x 5 columns, {moons_skipped} skipped; units: 5 rows; {bad} mismatches")
    assert len(fits) == 5297 and skipped == 1279, (len(fits), skipped)
    assert label_rows == 5297 and len(doc["moons"]) == 377
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
