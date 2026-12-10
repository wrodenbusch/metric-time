#!/usr/bin/env python3
"""Tests libs/sql/sqlite/emt.sql against the whole of vectors/vectors.json.

    python3 libs/sql/sqlite/test/test_sqlite.py

Uses the sqlite3 module of the Python standard library and an in-memory database.
Rows whose unix_ns does not fit a 64-bit integer cannot be stored in SQLite; they are
counted and reported, never silently dropped.
"""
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


def main():
    with open(VECTORS, encoding="utf-8") as fh:
        rows = json.load(fh)["instants"]
    assert len(rows) == 6576, len(rows)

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
    # derived columns that the vectors do not carry
    for stamp5, restricted5, url5 in db.execute("SELECT stamp5, restricted5, url5 FROM emt_view"):
        if restricted5 != stamp5.replace("@", "emt") or url5 != stamp5.replace("@", "%40"):
            bad += 1
    # a REAL is never treated as an instant
    db.execute("CREATE TABLE reals (id INTEGER PRIMARY KEY, created_ns)")
    db.execute("INSERT INTO reals VALUES (1, 1.5e18)")
    db.execute("DROP VIEW emt_source")
    db.execute("CREATE VIEW emt_source AS SELECT id, created_ns AS unix_ns FROM reals")
    if db.execute("SELECT count(*) FROM emt_view").fetchone()[0] != 0:
        bad += 1
        print("MISMATCH a floating-point unix_ns was accepted")

    print(f"sqlite {sqlite3.sqlite_version}: {len(fits)} rows x {len(COLUMNS)} columns checked, "
          f"{skipped} rows skipped (unix_ns outside 64-bit integers), {bad} mismatches")
    assert len(fits) == 5297 and skipped == 1279, (len(fits), skipped)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
