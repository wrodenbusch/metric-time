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
    (2026, 12, 28, 9, 30, 0, 0, "first day of the leap week of 2026, which belongs to no quarter"),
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
    ("Weekday", "EMT_WEEKDAY_NAME", (), lambda ns, f: lab(f)["weekday_name"]),
    ("Week (1-53)", "EMT_ISO_WEEK", (), lambda ns, f: str(lab(f)["iso_week"])),
    ("Quarter (1-4)", "EMT_QUARTER_NUMBER", (), lambda ns, f: "" if lab(f)["quarter_number"] is None else str(lab(f)["quarter_number"])),
    ("Long year", "EMT_LONG_YEAR", (), lambda ns, f: "TRUE" if f["long_year"] else "FALSE"),
    ("In words", "EMT_WORDS", ('"quarter"',), lambda ns, f: ref.words(f["week_year"], f["day"], "quarter")),
    ("Display", "EMT_WORDS", ('"display"',), lambda ns, f: ref.words(f["week_year"], f["day"], "display")),
    ("Moon and day", "EMT_WORDS", ('"moon"',), lambda ns, f: ref.words(f["week_year"], f["day"], "moon")),
]
DURATIONS = [  # (label, formula for the duration in days, its exact nanoseconds)
    ("30 minutes", "=30/1440", 30 * 60 * 10**9),
    ("3 hours", "=3/24", 3 * 3600 * 10**9),
    ("36 hours", "=36/24", 36 * 3600 * 10**9),
    ("1 h 30 min", "=1.5/24", 5400 * 10**9),
    ("86.4 seconds", "=86.4/86400", 86400 * 10**6),
    ("minus 2 hours", "=-2/24", -7200 * 10**9),
]
TITLE = "Earth Metric Time demo, spec 1.0 draft 7, v0.1"
NOTICE = ("Licensed under MIT OR Apache-2.0. Source, licence texts and documentation: "
          "https://github.com/wrodenbusch/metric-time (libs/spreadsheets); https://earthmetrictime.org")


def lab(f):
    return ref.labels(f["week_year"], f["day"])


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
    date_fmt = number_format(doc, "YYYY-MM-DD")

    props = doc.DocumentProperties
    props.Title = TITLE
    props.Subject = "Formulas that write a spreadsheet date-time as an Earth Metric Time stamp, and read it back"
    props.Description = NOTICE
    props.Keywords = ("Earth Metric Time", "EMT", "decimal time", "ISO week date", "spreadsheet formulas")
    demo.getCellByPosition(0, 0).setString("Earth Metric Time in a spreadsheet. Column A is a date-time in UTC; every other column is a formula. "
                                           "The year in a stamp is the ISO week-year, not the calendar year: see row 7.")
    demo.getCellByPosition(0, 1).setString(NOTICE)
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
            if func in ("EMT_STAMP", "EMT_DATE", "EMT_TIME", "EMT_MJD", "EMT_WORDS"):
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
    for j, (_, func, extra, _) in enumerate(COLUMNS):
        if func == "EMT_WORDS":
            cols.getByIndex(1 + j).Width = 7000

    # ---- recurrences: the 3rd Monday and the last Friday of each quarter
    sheets.insertNewByName("Recurrences", 1)
    rec = sheets.getByName("Recurrences")
    rec.getCellByPosition(0, 0).setString("Recurrences: the same day numbers every year. Change the week-year in B2.")
    rec.getCellByPosition(0, 1).setString("Week-year")
    rec.getCellByPosition(1, 1).setValue(2027)
    for j, h in enumerate(["Quarter", "3rd Monday (date)", "As a stamp", "Last Friday (date)", "As a stamp", "In words"]):
        cell = rec.getCellByPosition(j, 3)
        cell.setString(h)
        cell.CharWeight = 150.0
    rec_expected = []
    for q in range(1, 5):
        row = 3 + q
        rec.getCellByPosition(0, row).setValue(q)
        b = rec.getCellByPosition(1, row)
        b.setFormula(lo(F.plain("EMT_NTH_WEEKDAY_OF_QUARTER", "$B$2", f"A{row + 1}", 3, 1)))
        b.NumberFormat = date_fmt
        rec.getCellByPosition(2, row).setFormula(lo(F.plain("EMT_DATE", f"B{row + 1}")))
        d = rec.getCellByPosition(3, row)
        d.setFormula(lo(F.plain("EMT_NTH_WEEKDAY_OF_QUARTER", "$B$2", f"A{row + 1}", -1, 5)))
        d.NumberFormat = date_fmt
        rec.getCellByPosition(4, row).setFormula(lo(F.plain("EMT_DATE", f"D{row + 1}")))
        rec.getCellByPosition(5, row).setFormula(lo(F.plain("EMT_WORDS", f"D{row + 1}", '"quarter"')))
        d3 = ref.nth_weekday_of_quarter(2027, q, 3, 1)
        dl = ref.nth_weekday_of_quarter(2027, q, -1, 5)
        rec_expected.append([f"2027@{d3:03d}", f"2027@{dl:03d}", ref.words(2027, dl, "quarter")])
    rec.getCellByPosition(0, 9).setString("Next 3rd Monday of a quarter after column A of row 4 on Demo:")
    nd = rec.getCellByPosition(3, 9)
    nd.setFormula(lo(F.plain("EMT_NEXT_QUARTERLY", "$Demo.A4", 3, 1)))
    nd.NumberFormat = date_fmt
    n = rec.getCellByPosition(4, 9)
    n.setFormula(lo(F.plain("EMT_DATE", "D10")))
    rec_expected.append(["2027@014"])
    for j, w in enumerate((3000, 5200, 3300, 5200, 3300, 9000)):
        rec.Columns.getByIndex(j).Width = w

    # ---- durations: units and words (SPEC 3b)
    sheets.insertNewByName("Durations", 2)
    du = sheets.getByName("Durations")
    du.getCellByPosition(0, 0).setString("Durations are numbers of days. 1 deci = 2 h 24 min, 1 centi = 14 min 24 s, "
                                         "1 milli = 86.4 s. Column B is a duration; the others are formulas.")
    for j, h in enumerate(["What", "Duration (days)", "Days", "Centidays", "In words (short)", "In words (formal)"]):
        cell = du.getCellByPosition(j, 2)
        cell.setString(h)
        cell.CharWeight = 150.0
    dur_expected = []
    for i, (what, formula, ns) in enumerate(DURATIONS):
        row = 3 + i
        du.getCellByPosition(0, row).setString(what)
        du.getCellByPosition(1, row).setFormula(formula)
        b = f"B{row + 1}"
        for j, f in enumerate((F.plain("EMT_DURATION", b, '"d"', 3), F.plain("EMT_DURATION", b, '"cd"', 2),
                               F.plain("EMT_DURATION_WORDS", b, '"auto"', '"short"', 0),
                               F.plain("EMT_DURATION_WORDS", b, '"auto"', '"formal"', 0))):
            du.getCellByPosition(2 + j, row).setFormula(lo(f))
        dur_expected.append([ref.format_duration(ns, "d", 3), ref.format_duration(ns, "cd", 2),
                             ref.duration_words(ns, "auto", "short", 0), ref.duration_words(ns, "auto", "formal", 0)])
    for j, w in enumerate((4000, 4000, 3300, 3300, 4500, 5000)):
        du.Columns.getByIndex(j).Width = w

    sheets.insertNewByName("Parse", 3)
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

    sheets.insertNewByName("Formulas", 4)
    fs = sheets.getByName("Formulas")
    for j, h in enumerate(["Function", "What it gives", "Plain formula (A2 = the UTC date-time, or the stamp text for EMT_PARSE)"]):
        cell = fs.getCellByPosition(j, 0)
        cell.setString(h)
        cell.CharWeight = 150.0
    for i, (name, extra, _) in enumerate(F.LISTING):
        label = name + "(" + ", ".join(str(e) for e in extra) + ")"
        fs.getCellByPosition(0, 1 + i).setString(label)
        fs.getCellByPosition(1, 1 + i).setString(F.spec(name)[4])
        c = fs.getCellByPosition(2, 1 + i)
        c.NumberFormat = stamp_fmt
        c.setString(F.plain(name, *extra))      # stored as text: copy it into a formula cell
    fs.getCellByPosition(0, 2 + len(F.LISTING)).setString(NOTICE)
    for j, w in enumerate((5200, 14000, 30000)):
        fs.Columns.getByIndex(j).Width = w
    doc.calculateAll()
    return doc, (expected, parse_expected, rec_expected, dur_expected)


def check(doc, exp, label):
    expected, parse_expected, rec_expected, dur_expected = exp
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
    rec = doc.Sheets.getByName("Recurrences")
    for i, want_row in enumerate(rec_expected[:4]):
        got_row = [rec.getCellByPosition(c, 4 + i).getString() for c in (2, 4, 5)]
        if got_row != want_row:
            bad += 1
            print(f"     MISMATCH {label} Recurrences row {5 + i}: got {got_row!r}, expected {want_row!r}")
    if rec.getCellByPosition(4, 9).getString() != rec_expected[4][0]:
        bad += 1
        print(f"     MISMATCH {label} Recurrences E10: got {rec.getCellByPosition(4, 9).getString()!r}")
    props = doc.DocumentProperties
    if props.Title != TITLE or props.Description != NOTICE:
        bad += 1
        print(f"     MISMATCH {label} document properties: {props.Title!r}, {props.Description!r}")
    du = doc.Sheets.getByName("Durations")
    for i, want_row in enumerate(dur_expected):
        got_row = [du.getCellByPosition(2 + j, 3 + i).getString() for j in range(4)]
        if got_row != want_row:
            bad += 1
            print(f"     MISMATCH {label} Durations row {4 + i}: got {got_row!r}, expected {want_row!r}")
    cells = (sum(len(r) for r in expected) + len(parse_expected) + sum(len(r) for r in rec_expected)
             + sum(len(r) for r in dur_expected))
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
        doc, exp = build(desktop)
        bad += check(doc, exp, "as built")
        for ext, flt in (("ods", "calc8"), ("xlsx", "Calc MS Excel 2007 XML")):
            path = os.path.join(OUT, f"emt-demo.{ext}")
            doc.storeToURL(uno.systemPathToFileUrl(path), (pv("FilterName", flt),))
            again = desktop.loadComponentFromURL(uno.systemPathToFileUrl(path), "_blank", 0, (pv("Hidden", True),))
            bad += check(again, exp, f"emt-demo.{ext} re-opened")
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
