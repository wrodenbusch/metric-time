#!/usr/bin/env python3
"""Builds workbook/emt-demo.ods and workbook/emt-demo.xlsx with LibreOffice (run by
test/run.sh --workbook inside the test container), then re-opens both files and checks that
every demonstration cell shows the value the reference implementation gives."""
import os
import subprocess
import sys
import time
from fractions import Fraction

import uno
from com.sun.star.beans import PropertyValue
from com.sun.star.lang import Locale

ROOT = os.environ.get("EMT_ROOT", "/w")
OUT = os.environ.get("EMT_OUT", "/out")
sys.path.insert(0, os.path.join(ROOT, "reference"))
sys.path.insert(0, os.path.join(ROOT, "libs", "spreadsheets", "gen"))
import emt_ref as ref            # noqa: E402
import emt_formulas as F         # noqa: E402

SAMPLES = [  # (y, m, d, h, mi, s, ms, note)
    (2026, 12, 10, 12, 48, 57, 600, "the example in the specification: 53.4 % of the day"),
    (2026, 12, 10, 0, 0, 0, 0, "midnight UTC, the start of the day"),
    (2026, 12, 10, 18, 0, 0, 0, "18:00 UTC is 750emt"),
    (2027, 1, 1, 0, 0, 0, 0, "1 January 2027 is still week-year 2026"),
    (2027, 1, 4, 0, 0, 0, 0, "day 0 of week-year 2027 (a Monday)"),
    (2026, 12, 28, 9, 30, 0, 0, "first day of the leap week of 2026 (quarter 4)"),
    (2024, 12, 30, 0, 0, 0, 0, "30 December 2024 already belongs to week-year 2025"),
    (2000, 2, 29, 6, 0, 0, 0, "a leap day"),
    (1970, 1, 1, 0, 0, 0, 0, "the Unix epoch"),
    (2038, 1, 19, 3, 14, 7, 0, "the last second of 32-bit Unix time"),
    (1900, 3, 1, 0, 0, 0, 0, "the first supported day"),
    (9999, 12, 31, 23, 59, 59, 999, "the last supported millisecond"),
]
COLUMNS = [  # header, function, extra args, reference
    ("Stamp (3 digits)", "EMT_STAMP", (3,), lambda ns, f: ref.format_stamp(ns, 3)),
    ("Stamp (5 digits)", "EMT_STAMP", (5,), lambda ns, f: ref.format_stamp(ns, 5)),
    ("Date", "EMT_DATE", (), lambda ns, f: ref.format_stamp(ns, 0)),
    ("Time alone", "EMT_TIME", (3,), lambda ns, f: ref.format_time(ns, 3)),
    ("MJD", "EMT_MJD", (5,), lambda ns, f: ref.format_mjd(ns, 5)),
    ("Week-year", "EMT_WEEK_YEAR", (), lambda ns, f: str(f["week_year"])),
    ("Day (from 0)", "EMT_DAY", (), lambda ns, f: str(f["day"])),
    ("Weekday (0 = Mon)", "EMT_WEEKDAY", (), lambda ns, f: str(f["weekday"])),
    ("Week (from 0)", "EMT_WEEK", (), lambda ns, f: str(f["week"])),
    ("Quarter (0-3, 4 = leap week)", "EMT_QUARTER", (), lambda ns, f: str(f["quarter"])),
    ("Long year", "EMT_LONG_YEAR", (), lambda ns, f: "TRUE" if f["long_year"] else "FALSE"),
]
PARSE_SAMPLES = ["2026@346.534", "2026@346", "2026@346.53412", "2026@368", "2027@000.000", "2026emt346.534",
                 "2025@364", "2026@346.5341234567", "someone@example.com"]


def pv(name, value):
    p = PropertyValue()
    p.Name, p.Value = name, value
    return p


def lo(formula):
    return F.to_semicolons(formula)


def number_format(doc, code):
    formats = doc.NumberFormats
    loc = Locale("en", "US", "")
    key = formats.queryKey(code, loc, False)
    return key if key != -1 else formats.addNew(code, loc)


def sample_ns(s):
    y, m, d, h, mi, sec, ms, _ = s
    return ((ref.days_from_civil(y, m, d) * 86400 + h * 3600 + mi * 60 + sec) * 1000 + ms) * 10**6


def build(desktop):
    doc = desktop.loadComponentFromURL("private:factory/scalc", "_blank", 0, (pv("Hidden", True),))
    sheets = doc.Sheets
    demo = sheets.getByIndex(0)
    demo.Name = "Demo"
    stamp_fmt = number_format(doc, "@")
    dt_fmt = number_format(doc, "YYYY-MM-DD HH:MM:SS.000")

    demo.getCellByPosition(0, 0).setString("Earth Metric Time in a spreadsheet. Column A is a date-time in UTC; every other column is a formula. "
                                           "The year in a stamp is the ISO week-year, not the calendar year: see row 7.")
    headers = ["Date-time (UTC)"] + [c[0] for c in COLUMNS] + ["Note"]
    for j, h in enumerate(headers):
        cell = demo.getCellByPosition(j, 2)
        cell.setString(h)
        cell.CharWeight = 150.0
    expected = []
    for i, s in enumerate(SAMPLES):
        row = 3 + i
        ns = sample_ns(s)
        serial = float(Fraction(ns, ref.NS_PER_DAY) + 25569)
        a = demo.getCellByPosition(0, row)
        a.setValue(serial)
        a.NumberFormat = dt_fmt
        f = ref.from_unix_ns(ns)
        exp_row = []
        for j, (_, func, extra, want) in enumerate(COLUMNS):
            cell = demo.getCellByPosition(1 + j, row)
            cell.setFormula(lo(F.plain(func, f"A{row + 1}", *extra)))
            if func in ("EMT_STAMP", "EMT_DATE", "EMT_TIME", "EMT_MJD"):
                cell.NumberFormat = stamp_fmt
            exp_row.append(want(ns, f))
        expected.append(exp_row)
        demo.getCellByPosition(1 + len(COLUMNS), row).setString(s[7])
    demo.getCellByPosition(0, 4 + len(SAMPLES)).setString(
        "NOW() is local time, not UTC: subtract your UTC offset first, e.g. =NOW()-2/24 at UTC+2, then apply the formulas.")
    cols = demo.Columns
    cols.getByIndex(0).Width = 5200
    for j in range(1, 1 + len(COLUMNS)):
        cols.getByIndex(j).Width = 3300
    cols.getByIndex(1 + len(COLUMNS)).Width = 11000

    sheets.insertNewByName("Parse", 1)
    parse = sheets.getByName("Parse")
    for j, h in enumerate(["Stamp (text cell)", "Serial (date-time, UTC)", "Formatted back (3 digits)", "Note"]):
        cell = parse.getCellByPosition(j, 0)
        cell.setString(h)
        cell.CharWeight = 150.0
    parse_expected = []
    for i, text in enumerate(PARSE_SAMPLES):
        row = 1 + i
        t = parse.getCellByPosition(0, row)
        t.NumberFormat = stamp_fmt
        t.setString(text)
        b = parse.getCellByPosition(1, row)
        b.setFormula(lo(F.plain("EMT_PARSE", f"A{row + 1}")))
        b.NumberFormat = dt_fmt
        parse.getCellByPosition(2, row).setFormula(lo(F.plain("EMT_STAMP", f"B{row + 1}", 3)))
        try:
            ns = ref.parse(text)
            ok = "." not in text or len(text.split(".")[1]) <= 8
        except ValueError:
            ok = False
        parse_expected.append(ref.format_stamp(ns, 3) if ok else "#N/A")
    for row, note in ((7, "day 364 does not exist in 2025 (a short year)"), (8, "more than 8 fraction digits: refused"),
                      (9, "an e-mail address is not a stamp")):
        parse.getCellByPosition(3, row).setString(note)
    parse.getCellByPosition(3, 6).setString("the restricted form is accepted too")
    for j, w in enumerate((5200, 6200, 5200, 9000)):
        parse.Columns.getByIndex(j).Width = w

    sheets.insertNewByName("Formulas", 2)
    fs = sheets.getByName("Formulas")
    for j, h in enumerate(["Function", "What it gives", "Plain formula (A2 = the UTC date-time, or the stamp text for EMT_PARSE)"]):
        cell = fs.getCellByPosition(j, 0)
        cell.setString(h)
        cell.CharWeight = 150.0
    listing = [("EMT_STAMP", (3,)), ("EMT_STAMP", (5,)), ("EMT_STAMP", (8,)), ("EMT_DATE", ()), ("EMT_TIME", (3,)), ("EMT_TIME", (5,)),
               ("EMT_MJD", (5,)), ("EMT_RESTRICTED", (3,)), ("EMT_WEEK_YEAR", ()), ("EMT_DAY", ()), ("EMT_WEEKDAY", ()),
               ("EMT_WEEK", ()), ("EMT_QUARTER", ()), ("EMT_LEAP_WEEK", ()), ("EMT_LONG_YEAR", ()), ("EMT_MJD_DAY", ()),
               ("EMT_MILLIDAYS", ()), ("EMT_PARSE", ())]
    for i, (name, extra) in enumerate(listing):
        label = name + "(A2" + "".join(f", {e}" for e in extra) + ")"
        fs.getCellByPosition(0, 1 + i).setString(label)
        fs.getCellByPosition(1, 1 + i).setString(F.spec(name)[4])
        c = fs.getCellByPosition(2, 1 + i)
        c.NumberFormat = stamp_fmt
        c.setString(F.plain(name, "A2", *extra))      # stored as text: copy it into a formula cell
    for j, w in enumerate((5200, 14000, 30000)):
        fs.Columns.getByIndex(j).Width = w
    doc.calculateAll()
    return doc, expected, parse_expected


def check(doc, expected, parse_expected, label):
    doc.calculateAll()
    demo = doc.Sheets.getByName("Demo")
    bad = 0
    for i, exp_row in enumerate(expected):
        for j, want in enumerate(exp_row):
            got = demo.getCellByPosition(1 + j, 3 + i).getString()
            if got != want:
                bad += 1
                print(f"     MISMATCH {label} Demo row {4 + i} col {j + 2}: got {got!r}, expected {want!r}")
    parse = doc.Sheets.getByName("Parse")
    for i, want in enumerate(parse_expected):
        got = parse.getCellByPosition(2, 1 + i).getString()
        if got != want:
            bad += 1
            print(f"     MISMATCH {label} Parse row {2 + i}: got {got!r}, expected {want!r}")
    cells = sum(len(r) for r in expected) + len(parse_expected)
    print(("ok   " if bad == 0 else "FAIL ") + f"{label}: {cells} demonstration cells agree with the reference ({bad} mismatches)")
    return bad


def main():
    proc = subprocess.Popen(
        ["soffice", "-env:UserInstallation=file:///tmp/emt-lo-profile-wb", "--headless", "--invisible", "--norestore", "--nologo",
         "--nodefault", "--accept=socket,host=127.0.0.1,port=2004;urp;StarOffice.ComponentContext"],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    local = uno.getComponentContext()
    resolver = local.ServiceManager.createInstanceWithContext("com.sun.star.bridge.UnoUrlResolver", local)
    ctx = None
    for _ in range(240):
        try:
            ctx = resolver.resolve("uno:socket,host=127.0.0.1,port=2004;urp;StarOffice.ComponentContext")
            break
        except Exception:
            time.sleep(0.25)
    if ctx is None:
        raise SystemExit("LibreOffice did not start")
    desktop = ctx.ServiceManager.createInstanceWithContext("com.sun.star.frame.Desktop", ctx)
    bad = 0
    try:
        doc, expected, parse_expected = build(desktop)
        bad += check(doc, expected, parse_expected, "as built")
        for ext, flt in (("ods", "calc8"), ("xlsx", "Calc MS Excel 2007 XML")):
            path = os.path.join(OUT, f"emt-demo.{ext}")
            doc.storeToURL(uno.systemPathToFileUrl(path), (pv("FilterName", flt),))
            again = desktop.loadComponentFromURL(uno.systemPathToFileUrl(path), "_blank", 0, (pv("Hidden", True),))
            bad += check(again, expected, parse_expected, f"emt-demo.{ext} re-opened")
            again.close(True)
        doc.close(True)
    finally:
        try:
            desktop.terminate()
        except Exception:
            pass
        proc.wait(timeout=60)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
