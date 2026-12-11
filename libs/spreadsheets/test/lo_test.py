#!/usr/bin/env python3
"""Runs inside the test container (see run.sh). Drives LibreOffice Calc over UNO:

  1. builds a sheet from vectors/vectors.json (one row per instant inside the supported range),
     with every Earth Metric Time formula in its plain form and its LET form,
  2. recalculates, exports to CSV and compares every cell with the reference implementation,
  3. saves the sheet as .xlsx and .ods, re-opens each, recalculates, exports and compares again,
  4. repeats the core columns in a document that uses the 1904 date system,
  5. checks a few floating-point traps and whether this LibreOffice can execute LAMBDA.

Exit status 0 only if every comparison passes. Counts are printed, including every row skipped.
"""
import csv
import json
import math
import os
import re
import subprocess
import sys
import time
from fractions import Fraction

import uno
from com.sun.star.beans import PropertyValue

ROOT = os.environ.get("EMT_ROOT", "/w")
OUT = os.environ.get("EMT_OUT", "/out")
sys.path.insert(0, os.path.join(ROOT, "reference"))
sys.path.insert(0, os.path.join(ROOT, "libs", "spreadsheets", "gen"))
import emt_ref as ref            # noqa: E402
import emt_formulas as F         # noqa: E402

MS = 86400000
NS_PER_MS = 10**6
failures = []


def note(ok, label, detail=""):
    print(("ok   " if ok else "FAIL ") + label + (f" ({detail})" if detail else ""), flush=True)
    if not ok:
        failures.append(label)


def pv(name, value):
    p = PropertyValue()
    p.Name, p.Value = name, value
    return p


def start_office():
    proc = subprocess.Popen(
        ["soffice", "-env:UserInstallation=file:///tmp/emt-lo-profile",   # a throwaway profile: works for any uid
         "--headless", "--invisible", "--norestore", "--nologo", "--nodefault",
         "--accept=socket,host=127.0.0.1,port=2002;urp;StarOffice.ComponentContext"],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    local = uno.getComponentContext()
    resolver = local.ServiceManager.createInstanceWithContext("com.sun.star.bridge.UnoUrlResolver", local)
    for _ in range(240):   # one bounded wait for the office to come up
        try:
            ctx = resolver.resolve("uno:socket,host=127.0.0.1,port=2002;urp;StarOffice.ComponentContext")
            return proc, ctx.ServiceManager.createInstanceWithContext("com.sun.star.frame.Desktop", ctx), ctx
        except Exception:
            time.sleep(0.25)
    raise SystemExit("LibreOffice did not start")


def new_calc(desktop):
    return desktop.loadComponentFromURL("private:factory/scalc", "_blank", 0, (pv("Hidden", True),))


def url(path):
    return uno.systemPathToFileUrl(path)


def export_csv(doc, path):
    # separator ',', quote '"', UTF-8; numbers written with full precision, not as displayed
    doc.storeToURL(url(path), (pv("FilterName", "Text - txt - csv (StarCalc)"),
                               pv("FilterOptions", "44,34,76,1,,0,false,false,false,false,false,0")))
    with open(path, newline="", encoding="utf-8") as fh:
        return list(csv.reader(fh))


def fill(sheet, col, row, rows, formulas):
    """rows: list of lists. formulas=True uses the formula API (strings starting with '='),
    otherwise values and strings are stored exactly as given (no number recognition)."""
    rng = sheet.getCellRangeByPosition(col, row, col + len(rows[0]) - 1, row + len(rows) - 1)
    data = tuple(tuple(r) for r in rows)
    if formulas:
        rng.setFormulaArray(data)
    else:
        rng.setDataArray(data)


def lo(formula):
    return F.to_semicolons(formula)


def colname(i):
    s = ""
    i += 1
    while i:
        i, r = divmod(i - 1, 26)
        s = chr(65 + r) + s
    return s


def earliest_ms(day_start_ms, digits):
    """Reference for parsing at millisecond resolution: earliest whole ms inside the written
    interval, else the floor of its start (exact rational arithmetic)."""
    if not digits:
        return day_start_ms
    scale = 10 ** len(digits)
    start = Fraction(int(digits) * MS, scale)
    c = -((-start.numerator) // start.denominator)
    if c < start + Fraction(MS, scale):
        return day_start_ms + c
    return day_start_ms + start.numerator // start.denominator


def fields_of(ms_unix):
    ns = ms_unix * NS_PER_MS
    f = ref.from_unix_ns(ns)
    return ns, f


def bool_text(v):
    return "TRUE" if v else "FALSE"


# ---------------------------------------------------------------------------------------------
# rows from the vectors
# ---------------------------------------------------------------------------------------------

def select_rows(vectors, epoch_serial):
    """Instants inside 1900-03-01 .. 9999-12-31 after snapping to the nearest millisecond.
    A serial is a double: the cell gets the double nearest to the true instant, and the
    formulas are specified to answer for the nearest millisecond. Rows closer to a
    half-millisecond tie than a double can resolve at that date (about 2 microseconds in 2026,
    about 100 near the year 9999) are skipped: the double cannot say which side they are on."""
    rows, skipped_range, skipped_tie = [], 0, 0
    for r in vectors["instants"]:
        ns = int(r["unix_ns"])
        ms_true = Fraction(ns, NS_PER_MS)
        floor_ms = ms_true.numerator // ms_true.denominator
        frac = ms_true - floor_ms
        m = floor_ms + (1 if frac >= Fraction(1, 2) else 0)
        if not (F.FIRST_UNIX_DAY <= m // MS <= F.LAST_UNIX_DAY):
            skipped_range += 1
            continue
        serial = float(Fraction(ns, 86400 * 10**9) + epoch_serial)
        # what a double can resolve here, in ms: the serial's own spacing plus that of serial * 86400000
        noise = Fraction(math.ulp(serial)) * MS * 2 + Fraction(math.ulp(serial * MS))
        if abs(frac - Fraction(1, 2)) <= noise:
            skipped_tie += 1
            continue
        # A saved workbook keeps 15 significant digits of a number (measured: see STATUS.md), so
        # after save and re-open the serial may have moved by up to half a unit of its 15th digit
        # (0.43 ms at worst, for serials of a million and more, i.e. after the year 4637), on top
        # of the half-spacing errors of the double and of the product serial * 86400000.
        half15 = Fraction(10) ** (math.floor(math.log10(abs(serial))) - 14) * MS / 2
        tight = Fraction(math.ulp(serial)) * MS / 2 + Fraction(math.ulp(serial * MS)) / 2
        rows.append({"vec": r, "ns": ns, "ms": m, "serial": serial, "exact": ns == m * NS_PER_MS,
                     "survives_save": abs(frac - Fraction(1, 2)) > tight + half15})
    return rows, skipped_range, skipped_tie


FORMAT_COLUMNS = [   # header, function, extra args, expected(row) -> text as it appears in the CSV
    ("stamp0", "EMT_STAMP", (0,), lambda ns, f: ref.format_stamp(ns, 0)),
    ("stamp3", "EMT_STAMP", (3,), lambda ns, f: ref.format_stamp(ns, 3)),
    ("stamp5", "EMT_STAMP", (5,), lambda ns, f: ref.format_stamp(ns, 5)),
    ("stamp7", "EMT_STAMP", (7,), lambda ns, f: ref.format_stamp(ns, 7)),
    ("stamp8", "EMT_STAMP", (8,), lambda ns, f: ref.format_stamp(ns, 8)),
    ("date", "EMT_DATE", (), lambda ns, f: ref.format_stamp(ns, 0)),
    ("time3", "EMT_TIME", (3,), lambda ns, f: ref.format_time(ns, 3)),
    ("time5", "EMT_TIME", (5,), lambda ns, f: ref.format_time(ns, 5)),
    ("time8", "EMT_TIME", (8,), lambda ns, f: ref.format_time(ns, 8)),
    ("mjd0", "EMT_MJD", (0,), lambda ns, f: ref.format_mjd(ns, 0)),
    ("mjd3", "EMT_MJD", (3,), lambda ns, f: ref.format_mjd(ns, 3)),
    ("mjd5", "EMT_MJD", (5,), lambda ns, f: ref.format_mjd(ns, 5)),
    ("mjd8", "EMT_MJD", (8,), lambda ns, f: ref.format_mjd(ns, 8)),
    ("restricted3", "EMT_RESTRICTED", (3,), lambda ns, f: ref.format_restricted(ns, 3)),
    ("week_year", "EMT_WEEK_YEAR", (), lambda ns, f: str(f["week_year"])),
    ("day", "EMT_DAY", (), lambda ns, f: str(f["day"])),
    ("weekday", "EMT_WEEKDAY", (), lambda ns, f: str(f["weekday"])),
    ("week", "EMT_WEEK", (), lambda ns, f: str(f["week"])),
    ("quarter", "EMT_QUARTER", (), lambda ns, f: str(f["quarter"])),
    ("leap_week", "EMT_LEAP_WEEK", (), lambda ns, f: bool_text(f["leap_week"])),
    ("long_year", "EMT_LONG_YEAR", (), lambda ns, f: bool_text(f["long_year"])),
    ("mjd_day", "EMT_MJD_DAY", (), lambda ns, f: str(f["mjd_day"])),
    ("millidays", "EMT_MILLIDAYS", (), lambda ns, f: str(f["ns_of_day"] * 1000 // ref.NS_PER_DAY)),
    # draft 6: 1-based labels and dates in words (SPEC 3a)
    ("iso_week", "EMT_ISO_WEEK", (), lambda ns, f: str(ref.labels(f["week_year"], f["day"])["iso_week"])),
    ("iso_weekday", "EMT_ISO_WEEKDAY", (), lambda ns, f: str(ref.labels(f["week_year"], f["day"])["iso_weekday"])),
    ("quarter_number", "EMT_QUARTER_NUMBER", (), lambda ns, f: label_text(f, "quarter_number")),
    ("week_of_quarter", "EMT_WEEK_OF_QUARTER", (), lambda ns, f: label_text(f, "week_of_quarter")),
    ("weekday_name", "EMT_WEEKDAY_NAME", (), lambda ns, f: ref.labels(f["week_year"], f["day"])["weekday_name"]),
    # draft 7: moons
    ("moon", "EMT_MOON", (), lambda ns, f: label_text(f, "moon")),
    ("day_of_moon", "EMT_DAY_OF_MOON", (), lambda ns, f: label_text(f, "day_of_moon")),
] + [(f"words:{st}", "EMT_WORDS", (f'"{st}"',), (lambda st: lambda ns, f: ref.words(f["week_year"], f["day"], st))(st))
     for st in ("quarter", "season", "year", "week", "day", "display", "moon")]

WORD_STYLES = ("day", "quarter", "season", "year", "week", "display")


def label_text(f, key):
    v = ref.labels(f["week_year"], f["day"])[key]
    return "" if v is None else str(v)


def snap(ns, epoch_serial):
    """The serial a cell holds for an instant, the millisecond the formulas snap it to, and whether
    a double can tell which millisecond that is (see select_rows)."""
    ms_true = Fraction(ns, NS_PER_MS)
    floor_ms = ms_true.numerator // ms_true.denominator
    frac = ms_true - floor_ms
    m = floor_ms + (1 if frac >= Fraction(1, 2) else 0)
    serial = float(Fraction(ns, 86400 * 10**9) + epoch_serial)
    noise = Fraction(math.ulp(serial)) * MS * 2 + Fraction(math.ulp(serial * MS))
    return m, serial, abs(frac - Fraction(1, 2)) > noise


def build_main(desktop, rows, plain_parse_every):
    """One sheet: A serial | plain formulas | LET formulas | parse inputs and results."""
    doc = new_calc(desktop)
    doc.enableAutomaticCalculation(False)     # calculate once, at the end
    doc.addActionLock()
    sheet = doc.Sheets.getByIndex(0)
    n = len(rows)
    header, expected = ["serial"], [[] for _ in rows]
    fill(sheet, 0, 1, [[r["serial"]] for r in rows], False)
    col = 1
    for form in ("plain", "let"):
        for name, func, extra, exp in FORMAT_COLUMNS:
            make = F.plain if form == "plain" else F.let_formula
            fill(sheet, col, 1, [[lo(make(func, f"A{i + 2}", *extra))] for i in range(n)], True)
            header.append(f"{form}:{name}")
            for i, r in enumerate(rows):
                ns, f = fields_of(r["ms"])
                expected[i].append(exp(ns, f))
            col += 1
    # parsing: text in, serial out; checked as whole milliseconds since 1970 and by formatting back
    for label, text_of, digits in (
            ("date", lambda r: r["vec"]["date"], 0),
            ("stamp3", lambda r: r["vec"]["stamp3"], 3),
            ("stamp5", lambda r: r["vec"]["stamp5"], 5),
            ("stamp8", lambda r: ref.format_stamp(r["ms"] * NS_PER_MS, 8), 8),
            ("restricted3", lambda r: r["vec"]["restricted3"], 3)):
        texts = [text_of(r) for r in rows]
        tcol = col
        fill(sheet, tcol, 1, [[t] for t in texts], False)
        header.append(f"text:{label}")
        for i, t in enumerate(texts):
            expected[i].append(t)
        col += 1
        tl = colname(tcol)
        for form in ("let", "plain"):
            if form == "plain" and label != "stamp8":     # the plain parser is 4000 characters per cell: one column of it
                continue
            make = F.plain if form == "plain" else F.let_formula
            pcol = col
            fill(sheet, pcol, 1, [[lo(make("EMT_PARSE", f"{tl}{i + 2}"))] for i in range(n)], True)
            pl = colname(pcol)
            fill(sheet, pcol + 1, 1, [[f"=ROUND(({pl}{i + 2}-DATE(1970;1;1))*86400000;0)"] for i in range(n)], True)
            back = "EMT_RESTRICTED" if label == "restricted3" else "EMT_STAMP"
            fill(sheet, pcol + 2, 1, [[lo(F.let_formula(back, f"{pl}{i + 2}", digits))] for i in range(n)], True)
            header += [f"{form}:parse({label}) serial", f"{form}:parse({label}) unix ms", f"{form}:format(parse({label}))"]
            for i, t in enumerate(texts):
                # the text is the stamp of the TRUE instant, which can lie on the other side of
                # midnight from the snapped one (and then even outside the supported range)
                frac = t.split(".")[1] if "." in t else ""
                uday = ref.year_start(int(t[:4])) + int(t.split(".")[0][-3:])
                if F.FIRST_UNIX_DAY <= uday <= F.LAST_UNIX_DAY:
                    expected[i] += [None, str(earliest_ms(uday * MS, frac)), t]
                else:
                    expected[i] += [None, "#N/A", "#N/A"]
            col += 3
    fill(sheet, 0, 0, [header], False)
    doc.removeActionLock()
    return doc, header, expected


def compare(table, header, expected, label, keep=None):
    """keep: optional list of booleans, rows to compare (the others are counted by the caller)."""
    bad = 0
    cells = 0
    if len(table) != len(expected) + 1:
        note(False, f"{label}: row count", f"{len(table) - 1} rows in the CSV, {len(expected)} expected")
        return
    for i, exp_row in enumerate(expected):
        if keep is not None and not keep[i]:
            continue
        got_row = table[i + 1]
        for j, want in enumerate(exp_row):
            if want is None:
                continue
            cells += 1
            got = got_row[j + 1]
            # LibreOffice shows a logical result of LET as 1/0 rather than TRUE/FALSE
            if header[j + 1].startswith("let:") and want in ("TRUE", "FALSE") and got in ("1", "0"):
                got = "TRUE" if got == "1" else "FALSE"
            if got != want:
                bad += 1
                if bad <= 15:
                    print(f"     MISMATCH {label} row {i + 2} [{header[j + 1]}] serial {got_row[0]}: got {got!r}, expected {want!r}")
    used = len(expected) if keep is None else sum(keep)
    note(bad == 0, f"{label}: {used} rows, {cells} cells compared", f"{bad} mismatches")


def cell_text(cell):
    """What a cell shows, with numbers as exact integers where they are whole."""
    if cell.getError():
        return cell.getString()
    if cell.getType().value == "FORMULA" and cell.FormulaResultType2 == 2:   # text result
        return cell.getString()
    if cell.getString() in ("TRUE", "FALSE"):
        return cell.getString()
    v = cell.getValue()
    if cell.getString() == "" and v == 0:
        return ""
    return str(int(v)) if v == int(v) else repr(v)


def check_table(sheet, cases, first_col, label):
    """cases: list of rows; each row a list of (formula or None, expected text) per column from first_col."""
    bad = cells = 0
    for i, row in enumerate(cases):
        for j, (_, want) in enumerate(row):
            if want is None:
                continue
            cells += 1
            got = cell_text(sheet.getCellByPosition(first_col + j, i))
            if got != want:
                bad += 1
                if bad <= 15:
                    print(f"     MISMATCH {label} row {i + 1} col {first_col + j}: got {got!r}, expected {want!r}")
    note(bad == 0, f"{label}: {len(cases)} rows, {cells} cells compared", f"{bad} mismatches")


def draft6(desktop, vectors):
    """SPEC 3a vector sections words, recur_quarter, recur_year, next_quarterly, plus argument checks
    and the examples printed in formulas.md. (words_bad is about reading words, which the formulas do
    not do: see STATUS.md; the Apps Script tests cover it.)"""
    want = {"words": 377, "words_bad": 17, "recur_quarter": 60, "recur_year": 25, "next_quarterly": 60}
    note(all(len(vectors[k]) == n for k, n in want.items()), "draft 6 vector sections present with their pinned sizes",
         ", ".join(f"{k} {len(vectors[k])}" for k in want))
    serial_of_day = lambda y, d: 25569 + ref.year_start(y) + d     # midnight, 1900 date system

    # ---- words: labels and every style, plain (one fixed style each) and LET (style as an argument)
    doc = new_calc(desktop)
    sheet = doc.Sheets.getByIndex(0)
    rows, skipped = [], 0
    for w in vectors["words"]:
        y, d = w["week_year"], int(w["day"].split()[-1])
        if not (1900 <= y <= 9999 and F.FIRST_UNIX_DAY <= ref.year_start(y) + d <= F.LAST_UNIX_DAY):
            skipped += 1
            continue
        rows.append((w, serial_of_day(y, d) + 0.75))        # 18:00 UTC: the time of day must not matter
    fill(sheet, 0, 0, [[r[1]] for r in rows], False)
    fill(sheet, 1, 0, [["quarter"] for _ in rows], False)    # a style held in a cell
    cases = []
    for i, (w, _) in enumerate(rows):
        a = f"A{i + 1}"
        row = [(F.plain("EMT_ISO_WEEK", a), str(w["iso_week"])), (F.plain("EMT_ISO_WEEKDAY", a), str(w["iso_weekday"])),
               (F.plain("EMT_QUARTER_NUMBER", a), "" if w["quarter_number"] is None else str(w["quarter_number"])),
               (F.plain("EMT_WEEK_OF_QUARTER", a), "" if w["week_of_quarter"] is None else str(w["week_of_quarter"])),
               (F.plain("EMT_WEEKDAY_NAME", a), w["weekday_name"]),
               (F.let_formula("EMT_LEAP_WEEK", a), "1" if w["leap_week"] else "0"),
               (F.plain("EMT_WORDS", a, f"B{i + 1}"), w["quarter"]),        # the general plain form, style from a cell
               (F.plain("EMT_WORDS", a), w["quarter"])]                     # style omitted: "quarter"
        for st in WORD_STYLES:
            row.append((F.plain("EMT_WORDS", a, f'"{st}"'), w[st]))
            row.append((F.let_formula("EMT_WORDS", a, f'"{st}"'), w[st]))
        cases.append(row)
    fill(sheet, 2, 0, [[lo(f) for f, _ in row] for row in cases], True)
    doc.calculateAll()
    check_table(sheet, cases, 2, f"words: labels and all six styles ({skipped} rows outside 1900-03-01..9999-12-31 skipped)")
    note(len(rows) + skipped == 377, "every words row is either used or counted as skipped")
    doc.close(True)

    # ---- recurrences: recur_quarter and recur_year give day numbers; the formulas give the date
    doc = new_calc(desktop)
    sheet = doc.Sheets.getByIndex(0)
    cases = []
    for c in vectors["recur_quarter"]:
        args = (c["week_year"], c["quarter_number"], c["n"], c["iso_weekday"])
        want = str(serial_of_day(c["week_year"], c["day"]))
        cases.append([(F.plain("EMT_NTH_WEEKDAY_OF_QUARTER", *args), want), (F.let_formula("EMT_NTH_WEEKDAY_OF_QUARTER", *args), want)])
    for c in vectors["recur_year"]:
        args = (c["week_year"], c["n"], c["iso_weekday"])
        want = str(serial_of_day(c["week_year"], c["day"]))
        cases.append([(F.plain("EMT_NTH_WEEKDAY_OF_YEAR", *args), want), (F.let_formula("EMT_NTH_WEEKDAY_OF_YEAR", *args), want)])
    # out-of-range arguments and dates outside the supported range give #N/A
    na = [("EMT_NTH_WEEKDAY_OF_QUARTER", (2026, 1, 0, 1)), ("EMT_NTH_WEEKDAY_OF_QUARTER", (2026, 1, 14, 1)),
          ("EMT_NTH_WEEKDAY_OF_QUARTER", (2026, 1, -14, 1)), ("EMT_NTH_WEEKDAY_OF_QUARTER", (2026, 0, 1, 1)),
          ("EMT_NTH_WEEKDAY_OF_QUARTER", (2026, 5, 1, 1)), ("EMT_NTH_WEEKDAY_OF_QUARTER", (2026, 1, 1, 0)),
          ("EMT_NTH_WEEKDAY_OF_QUARTER", (2026, 1, 1, 8)), ("EMT_NTH_WEEKDAY_OF_QUARTER", (2026, 1, 1.5, 1)),
          ("EMT_NTH_WEEKDAY_OF_QUARTER", (1899, 1, 1, 1)), ("EMT_NTH_WEEKDAY_OF_QUARTER", (1900, 1, 1, 1)),
          ("EMT_NTH_WEEKDAY_OF_QUARTER", (10000, 1, 1, 1)), ("EMT_NTH_WEEKDAY_OF_QUARTER", (9999, 4, -1, 7)),
          ("EMT_NTH_WEEKDAY_OF_YEAR", (2025, 53, 1)), ("EMT_NTH_WEEKDAY_OF_YEAR", (2025, -53, 1)),
          ("EMT_NTH_WEEKDAY_OF_YEAR", (2026, 54, 1)), ("EMT_NTH_WEEKDAY_OF_YEAR", (2026, 0, 1)),
          ("EMT_NTH_WEEKDAY_OF_YEAR", (2026, 1, 8)), ("EMT_NTH_WEEKDAY_OF_YEAR", (1900, 1, 1))]
    for func, args in na:
        cases.append([(F.plain(func, *args), "#N/A"), (F.let_formula(func, *args), "#N/A")])
    ok_edge = [("EMT_NTH_WEEKDAY_OF_QUARTER", (1900, 1, 9, 4), serial_of_day(1900, 59)),     # 1900-03-01, first supported day
               ("EMT_NTH_WEEKDAY_OF_YEAR", (2026, 53, 7), serial_of_day(2026, 370)),          # last day of a long year
               ("EMT_NTH_WEEKDAY_OF_YEAR", (2026, -53, 1), serial_of_day(2026, 0)),
               ("EMT_NTH_WEEKDAY_OF_QUARTER", (9999, 4, -1, 5), serial_of_day(9999, 361))]    # 9999-12-31
    for func, args, want in ok_edge:
        cases.append([(F.plain(func, *args), str(want)), (F.let_formula(func, *args), str(want))])
    fill(sheet, 0, 0, [[lo(f) for f, _ in row] for row in cases], True)
    doc.calculateAll()
    check_table(sheet, cases, 0, f"recur_quarter (60) and recur_year (25), plain and LET, plus {len(na)} refusals and {len(ok_edge)} edge dates")
    doc.close(True)

    # ---- next_quarterly: an instant in, the date of the next nth weekday of a quarter out
    doc = new_calc(desktop)
    sheet = doc.Sheets.getByIndex(0)
    rows, skipped = [], 0
    for c in vectors["next_quarterly"]:
        ns = int(c["after_unix_ns"])
        m, serial, clear = snap(ns, 25569)
        # the formulas see the instant at millisecond resolution; skip a row only if that changes the answer
        if not clear or ref.next_quarterly(m * NS_PER_MS, c["n"], c["iso_weekday"]) != int(c["next_unix_ns"]):
            skipped += 1
            continue
        rows.append((c, serial))
    extra = [(ref.days_from_civil(2026, 12, 10), 3, 1), (ref.days_from_civil(2027, 1, 18), 3, 1),   # on the day itself: strictly after
             (ref.days_from_civil(2026, 12, 28), -1, 7), (ref.days_from_civil(2026, 12, 27), -1, 7),  # leap week and Q4's last Sunday
             (ref.days_from_civil(2026, 12, 26), -1, 7), (ref.days_from_civil(2026, 1, 1), 1, 1)]
    for uday, n, wd in extra:
        for frac in (0, 0.5):
            ns = uday * ref.NS_PER_DAY + int(frac * ref.NS_PER_DAY)
            rows.append(({"after_unix_ns": str(ns), "n": n, "iso_weekday": wd,
                          "next_unix_ns": str(ref.next_quarterly(ns, n, wd))}, float(Fraction(ns, ref.NS_PER_DAY) + 25569)))
    fill(sheet, 0, 0, [[r[1]] for r in rows], False)
    cases = []
    for i, (c, _) in enumerate(rows):
        want = str(25569 + int(c["next_unix_ns"]) // ref.NS_PER_DAY)
        args = (f"A{i + 1}", c["n"], c["iso_weekday"])
        cases.append([(F.plain("EMT_NEXT_QUARTERLY", *args), want), (F.let_formula("EMT_NEXT_QUARTERLY", *args), want)])
    for args in (("A1", 0, 1), ("A1", 14, 1), ("A1", 1, 0), ("A1", 1, 8), ("DATE(1900;2;28)", 1, 1), ("DATE(9999;12;20)", 1, 1)):
        cases.append([(F.plain("EMT_NEXT_QUARTERLY", *args), "#N/A"), (F.let_formula("EMT_NEXT_QUARTERLY", *args), "#N/A")])
    fill(sheet, 1, 0, [[lo(f) for f, _ in row] for row in cases], True)
    doc.calculateAll()
    check_table(sheet, cases, 1, f"next_quarterly: {len(rows) - len(extra) * 2} vector rows ({skipped} skipped), "
                f"{len(extra) * 2} edge cases, 6 refusals, plain and LET")
    note(skipped == 0, "no next_quarterly row needed skipping", str(skipped))
    doc.close(True)

    # ---- argument checks for the label and words functions
    doc = new_calc(desktop)
    sheet = doc.Sheets.getByIndex(0)
    sheet.getCellByPosition(0, 0).setValue(serial_of_day(2026, 346) + 0.534)
    cases = [[(F.plain("EMT_WORDS", "A1", "B1"), "#N/A"), (F.let_formula("EMT_WORDS", "A1", '"bogus"'), "#N/A")],
             [(F.plain("EMT_WORDS", "DATE(1900;2;28)"), "#N/A"), (F.plain("EMT_ISO_WEEK", "DATE(1900;2;28)"), "#N/A")],
             [(F.plain("EMT_WORDS", "A1", '"quarter"'), "the 11th Thursday of Q4 2026"),
              (F.let_formula("EMT_WORDS", "A1", '"Quarter"'), "#N/A")]]       # style names are exact
    sheet.getCellByPosition(1, 0).setString("bogus")
    fill(sheet, 2, 0, [[lo(f) for f, _ in row] for row in cases], True)
    doc.calculateAll()
    check_table(sheet, cases, 2, "label and words functions refuse unknown styles and unsupported dates")
    doc.close(True)

    # ---- every example printed in formulas.md
    doc = new_calc(desktop)
    sheet = doc.Sheets.getByIndex(0)
    sheet.getCellByPosition(0, 1).setValue(serial_of_day(2026, 346) + 0.534)          # A2: 2026-12-10 12:48:57.6
    sheet.getCellByPosition(1, 1).setString("2026@346.534")                             # B2: the stamp text
    sheet.getCellByPosition(0, 2).setFormula("=30/1440")                                # A3: 30 minutes
    bad = 0
    for k, (name, args, example) in enumerate(F.LISTING):
        if name == "EMT_PARSE":
            args = ("B2",)
        if name in ("EMT_DURATION", "EMT_DURATION_WORDS"):     # documented as "when B2 holds 30 minutes"
            args = ("A3",) + tuple(args[1:])
        c = sheet.getCellByPosition(2 + k, 1)
        c.setFormula(lo(F.plain(name, *args)))
        d = sheet.getCellByPosition(2 + k, 2)
        d.setFormula(lo(F.plain("EMT_STAMP", f"{colname(2 + k)}2", 3)))
    doc.calculateAll()
    for k, (name, args, example) in enumerate(F.LISTING):
        got = cell_text(sheet.getCellByPosition(2 + k, 1))
        if example.startswith("the serial of"):
            stamp = sheet.getCellByPosition(2 + k, 2).getString()
            m = re.search(r"shows as (\S+)$|for the text (\S+)$", example)
            wanted = (m.group(1) + ".000") if m.group(1) else m.group(2)
            okk = stamp == wanted
        elif name in ("EMT_DURATION", "EMT_DURATION_WORDS", "EMT_UNIT"):
            okk = got == re.split(r",| \(", example)[0]
        else:
            okk = got == example
        if not okk:
            bad += 1
            print(f"     MISMATCH formulas.md example {name}{args}: got {got!r}, documented {example!r}")
    note(bad == 0, f"all {len(F.LISTING)} examples printed in formulas.md are what the formulas give", f"{bad} wrong")
    doc.close(True)


DUR_POW = {"d": 0, "dd": 1, "cd": 2, "md": 3, "ud": 6}


def dur_expected(fn, ms, unit, digits):
    """What a duration formula should give for a duration snapped to ms: the reference, or #N/A where
    the formulas refuse (the exact integer arithmetic would need a numerator of 10^15 or more)."""
    u = unit if unit != "auto" else ref._auto_unit(ms * NS_PER_MS)
    dee = digits + DUR_POW["ud" if u == "µd" else u]
    if abs(ms) * 10 ** max(dee - 5, 0) >= 10**15:
        return "#N/A"
    return fn(ms * NS_PER_MS)


def draft7(desktop, vectors):
    """SPEC draft 7 sections the formulas can be held to: units, duration_units, duration_words and
    moons. (duration_words_ok/_bad, moons_bad and the changed duration_ok/_bad are about READING text,
    which the formulas do not do; the Google Sheets tests cover them.)"""
    want = {"units": 5, "duration_units": 52, "duration_words": 50, "duration_words_ok": 19,
            "duration_words_bad": 24, "moons": 377, "moons_bad": 14, "duration_ok": 27, "duration_bad": 26}
    note(all(len(vectors[k]) == n for k, n in want.items()), "draft 7 vector sections present with their pinned sizes",
         ", ".join(f"{k} {len(vectors[k])}" for k in want))
    note(vectors["spec_version"] == "1.0-draft7", "vectors are spec 1.0-draft7")

    # ---- units: EMT_UNIT gives the size as a spreadsheet duration (days)
    doc = new_calc(desktop)
    sheet = doc.Sheets.getByIndex(0)
    cases = [[(F.plain("EMT_UNIT", f'"{u["symbol"]}"'), repr(int(u["ns"]) / ref.NS_PER_DAY) if int(u["ns"]) != ref.NS_PER_DAY else "1"),
              (F.let_formula("EMT_UNIT", f'"{u["symbol"]}"'), repr(int(u["ns"]) / ref.NS_PER_DAY) if int(u["ns"]) != ref.NS_PER_DAY else "1")]
             for u in vectors["units"]]
    cases.append([(F.plain("EMT_UNIT", '"µd"'), repr(1e-06)), (F.plain("EMT_UNIT", '"h"'), "#N/A")])
    # 100 centidays, 10 decidays, 1000 millidays make a day, exactly, in the sheet
    cases.append([(F.plain("EMT_DURATION", F.plain("EMT_UNIT", '"cd"')[1:] + "*100", '"d"', 0), "1d"),
                  (F.plain("EMT_DURATION", F.plain("EMT_UNIT", '"md"')[1:] + "*1000", '"cd"', 0), "100cd")])
    fill(sheet, 0, 0, [[lo(f) for f, _ in row] for row in cases], True)
    doc.calculateAll()
    check_table(sheet, cases, 0, "units: EMT_UNIT for all five symbols (and µd), plain and LET")
    doc.close(True)

    # ---- duration_units and duration_words: a duration of days in a cell, snapped to the millisecond
    def dur_rows(section):
        rows, skipped, exact = [], 0, 0
        for r in vectors[section]:
            ns = int(r["ns"])
            m, value, clear = snap(ns, 0)
            if not clear:
                skipped += 1
                continue
            exact += ns == m * NS_PER_MS
            rows.append((r, m, value))
        return rows, skipped, exact

    doc = new_calc(desktop)
    sheet = doc.Sheets.getByIndex(0)
    rows, skipped, exact = dur_rows("duration_units")
    fill(sheet, 0, 0, [[v] for _, _, v in rows], False)
    cases, vector_cells = [], 0
    for i, (r, m, _) in enumerate(rows):
        row = []
        for unit, ps in (("dd", (0, 3, 13)), ("cd", (0, 2, 12))):
            for p in ps:
                want = dur_expected(lambda n: ref.format_duration(n, unit, p), m, unit, p)
                if want != "#N/A" and int(r["ns"]) == m * NS_PER_MS:
                    assert want == r[f"{unit}{p}"]
                    vector_cells += 1
                row.append((F.plain("EMT_DURATION", f"A{i + 1}", f'"{unit}"', p), want))
                row.append((F.let_formula("EMT_DURATION", f"A{i + 1}", f'"{unit}"', p), want))
        cases.append(row)
    fill(sheet, 1, 0, [[lo(f) for f, _ in row] for row in cases], True)
    doc.calculateAll()
    check_table(sheet, cases, 1, f"duration_units: {len(rows)} rows ({exact} whole milliseconds, the rest snapped; {skipped} "
                f"skipped at a half-millisecond tie), dd and cd at 0/3/13 and 0/2/12 digits, plain and LET; "
                f"{vector_cells} cells equal the vector strings themselves")
    doc.close(True)

    doc = new_calc(desktop)
    sheet = doc.Sheets.getByIndex(0)
    rows, skipped, exact = dur_rows("duration_words")
    fill(sheet, 0, 0, [[v, "auto", "formal"] for _, _, v in rows], False)
    cases, vector_cells = [], 0
    for i, (r, m, _) in enumerate(rows):
        a = f"A{i + 1}"
        row = []
        for k, wv in r.items():
            if k == "ns":
                continue
            am = re.fullmatch(r"auto_(short|formal)", k)
            if am:
                unit, style, p = "auto", am.group(1), 0
            else:
                mm = re.fullmatch(r"(short|formal)_([a-z]+)([0-9]+)", k)
                style, unit, p = mm.group(1), mm.group(2), int(mm.group(3))
            want = dur_expected(lambda n: ref.duration_words(n, unit, style, p), m, unit, p)
            if want != "#N/A" and int(r["ns"]) == m * NS_PER_MS:
                assert want == wv
                vector_cells += 1
            row.append((F.plain("EMT_DURATION_WORDS", a, f'"{unit}"', f'"{style}"', p), want))
            row.append((F.let_formula("EMT_DURATION_WORDS", a, f'"{unit}"', f'"{style}"', p), want))
        # the general plain form, unit and style read from cells
        row.append((F.plain("EMT_DURATION_WORDS", a, f"B{i + 1}", f"C{i + 1}", 0),
                    dur_expected(lambda n: ref.duration_words(n, "auto", "formal", 0), m, "auto", 0)))
        cases.append(row)
    fill(sheet, 3, 0, [[lo(f) for f, _ in row] for row in cases], True)
    doc.calculateAll()
    check_table(sheet, cases, 3, f"duration_words: {len(rows)} rows ({exact} whole milliseconds; {skipped} skipped at a tie), "
                f"all 14 forms, plain and LET, plus the general plain form; {vector_cells} cells equal the vector strings themselves")
    doc.close(True)

    # ---- refusals and the examples of SPEC 3b
    doc = new_calc(desktop)
    sheet = doc.Sheets.getByIndex(0)
    sheet.getCellByPosition(0, 0).setFormula("=30/1440")          # 30 minutes
    sheet.getCellByPosition(0, 1).setFormula("=3/24")
    sheet.getCellByPosition(0, 2).setFormula("=36/24")
    sheet.getCellByPosition(0, 3).setFormula("=-30/1440")
    sheet.getCellByPosition(1, 0).setString("Short")
    cases = [[(F.plain("EMT_DURATION_WORDS", "A1"), "2 centi"), (F.let_formula("EMT_DURATION_WORDS", "A1"), "2 centi")],
             [(F.plain("EMT_DURATION_WORDS", "A2"), "1 deci"), (F.plain("EMT_DURATION_WORDS", "A3", '"auto"', '"formal"'), "1 day")],
             [(F.plain("EMT_DURATION", "A1", '"cd"', 2), "2.08cd"), (F.plain("EMT_DURATION_WORDS", "A4", '"auto"', '"formal"'), "-2 centidays")],
             [(F.plain("EMT_DURATION", "A1"), "0.020d"), (F.plain("EMT_DURATION", "A1", '"µd"', 0), "20833ud")],
             [(F.plain("EMT_DURATION", "A1", '"h"'), "#N/A"), (F.plain("EMT_DURATION", "A1", '"Cd"'), "#N/A")],
             [(F.plain("EMT_DURATION", "A1", '"cd"', 16), "#N/A"), (F.plain("EMT_DURATION", "A1", '"cd"', 1.5), "#N/A")],
             [(F.plain("EMT_DURATION_WORDS", "A1", '"auto"', "B1"), "#N/A"), (F.let_formula("EMT_DURATION_WORDS", "A1", '"auto"', '"casual"'), "#N/A")],
             [(F.plain("EMT_DURATION", "1000000", '"ud"', 3), "#N/A"), (F.plain("EMT_DURATION", "1000000", '"d"', 3), "1000000.000d")]]
    fill(sheet, 2, 0, [[lo(f) for f, _ in row] for row in cases], True)
    doc.calculateAll()
    check_table(sheet, cases, 2, "durations: SPEC 3b examples (30 minutes is 2 centi), and refusals of unknown units, styles and digits")
    doc.close(True)

    # ---- moons
    doc = new_calc(desktop)
    sheet = doc.Sheets.getByIndex(0)
    rows, skipped = [], 0
    for r in vectors["moons"]:
        y, d = r["week_year"], r["day"]
        if not (1900 <= y <= 9999 and F.FIRST_UNIX_DAY <= ref.year_start(y) + d <= F.LAST_UNIX_DAY):
            skipped += 1
            continue
        rows.append((r, 25569 + ref.year_start(y) + d + 0.25))
    fill(sheet, 0, 0, [[v] for _, v in rows], False)
    cases = []
    for i, (r, _) in enumerate(rows):
        a = f"A{i + 1}"
        blank = lambda v: "" if v is None else str(v)
        cases.append([(F.plain("EMT_MOON", a), blank(r["moon"])), (F.let_formula("EMT_MOON", a), blank(r["moon"])),
                      (F.plain("EMT_DAY_OF_MOON", a), blank(r["day_of_moon"])), (F.let_formula("EMT_DAY_OF_MOON", a), blank(r["day_of_moon"])),
                      (F.plain("EMT_WORDS", a, '"moon"'), r["words"]), (F.let_formula("EMT_WORDS", a, '"moon"'), r["words"])])
    fill(sheet, 1, 0, [[lo(f) for f, _ in row] for row in cases], True)
    doc.calculateAll()
    check_table(sheet, cases, 1, f"moons: {len(rows)} rows ({skipped} outside the supported range skipped), moon, day of moon "
                f"and the moon style, plain and LET")
    note(len(rows) + skipped == 377, "every moons row is either used or counted as skipped")
    doc.close(True)


def main():
    with open(os.path.join(ROOT, "vectors", "vectors.json"), encoding="utf-8") as fh:
        vectors = json.load(fh)
    note(len(vectors["instants"]) == 6576, "vectors: 6576 instants loaded")
    proc, desktop, ctx = start_office()
    try:
        info = ctx.ServiceManager.createInstanceWithContext("com.sun.star.configuration.ConfigurationProvider", ctx)
        node = info.createInstanceWithArguments("com.sun.star.configuration.ConfigurationAccess",
                                                (pv("nodepath", "/org.openoffice.Setup/Product"),))
        version = node.getByName("ooSetupVersionAboutBox")
        print(f"LibreOffice {version}", flush=True)

        # ---- capability probes ---------------------------------------------------------------
        probe = new_calc(desktop)
        ps = probe.Sheets.getByIndex(0)
        ps.getCellByPosition(0, 0).setFormula("=LET(x;2;x*21)")
        ps.getCellByPosition(0, 1).setFormula("=LAMBDA(x;x+1)(41)")
        ps.getCellByPosition(0, 2).setFormula('=ISOWEEKNUM(DATE(2026;12;10))')
        probe.calculateAll()
        has_let = ps.getCellByPosition(0, 0).getValue() == 42 and ps.getCellByPosition(0, 0).getError() == 0
        lam = ps.getCellByPosition(0, 1)
        has_lambda = lam.getValue() == 42 and lam.getError() == 0
        print(f"capability: LET {'supported' if has_let else 'NOT supported'}; LAMBDA "
              f"{'supported' if has_lambda else 'NOT supported'} (cell shows {lam.getString()!r}, error code {lam.getError()})")
        note(has_let, "this LibreOffice executes LET, so the LAMBDA bodies can be run as LET formulas")
        probe.close(True)

        # ---- main sheet, 1900 date system ----------------------------------------------------
        rows, skipped_range, skipped_tie = select_rows(vectors, 25569)
        exact = sum(1 for r in rows if r["exact"])
        print(f"rows: {len(rows)} instants used ({exact} are whole milliseconds, {len(rows) - exact} are snapped to the "
              f"nearest millisecond); skipped {skipped_range} outside 1900-03-01..9999-12-31 and {skipped_tie} closer to a "
              f"half-millisecond tie than a double can resolve", flush=True)
        note(len(rows) + skipped_range + skipped_tie == 6576, "every vector row is either used or counted as skipped")
        # the double really does snap to the intended millisecond (what the formulas rely on)
        note(all(round(r["serial"] * MS) == r["ms"] + 25569 * MS for r in rows),
             "the nearest double of every used instant snaps to its millisecond")
        t0 = time.time()
        doc, header, expected = build_main(desktop, rows, 1)
        print(f"     (formulas set in {time.time() - t0:.0f} s)", flush=True)
        doc.calculateAll()
        print(f"     (calculated after {time.time() - t0:.0f} s)", flush=True)
        table = export_csv(doc, os.path.join(OUT, "vectors-1900.csv"))
        note(table[0] == header, "CSV header round-trips")
        compare(table, header, expected, "LibreOffice, fresh document")
        print(f"     ({len(header) - 1} columns; built, calculated and exported in {time.time() - t0:.0f} s)", flush=True)

        # ---- the same document through .xlsx and .ods ----------------------------------------
        for ext, flt in (("xlsx", "Calc MS Excel 2007 XML"), ("ods", "calc8")):
            path = os.path.join(OUT, f"vectors-1900.{ext}")
            doc.storeToURL(url(path), (pv("FilterName", flt),))
            again = desktop.loadComponentFromURL(url(path), "_blank", 0, (pv("Hidden", True),))
            again.calculateAll()
            table2 = export_csv(again, os.path.join(OUT, f"vectors-1900-from-{ext}.csv"))
            keep = [r["survives_save"] for r in rows]
            note(all(k for k, r in zip(keep, rows) if r["exact"]), f".{ext}: every whole-millisecond row is compared after the save")
            compare(table2, header, expected, f"saved as .{ext}, re-opened and recalculated "
                    f"({len(rows) - sum(keep)} rows left out: a 15-digit serial cannot say which millisecond they snap to)", keep)
            changed = sum(1 for a, b in zip(table[1:], table2[1:]) if a[1:] != b[1:])
            print(f"     ({changed} rows read differently after the save; all of them are among the rows left out: "
                  f"{all(not k for k, a, b in zip(keep, table[1:], table2[1:]) if a[1:] != b[1:])})")
            again.close(True)
        doc.close(True)

        # ---- 1904 date system ----------------------------------------------------------------
        doc = new_calc(desktop)
        nd = uno.createUnoStruct("com.sun.star.util.Date")
        nd.Day, nd.Month, nd.Year = 1, 1, 1904
        doc.NullDate = nd
        sheet = doc.Sheets.getByIndex(0)
        sheet.getCellByPosition(0, 0).setFormula("=DATE(1970;1;1)")
        doc.calculateAll()
        epoch1904 = sheet.getCellByPosition(0, 0).getValue()
        note(epoch1904 == 24107, "1904 system is active (DATE(1970;1;1) = 24107)", str(epoch1904))
        rows4, _, _ = select_rows(vectors, 24107)
        n = len(rows4)
        fill(sheet, 0, 1, [[r["serial"]] for r in rows4], False)
        cols4 = [c for c in FORMAT_COLUMNS if c[0] in ("stamp5", "stamp8", "time3", "mjd5", "week_year", "day", "weekday", "week", "mjd_day",
                                         "iso_week", "quarter_number", "words:quarter", "words:display")]
        header4, expected4 = ["serial"], [[] for _ in rows4]
        col = 1
        for name, func, extra, exp in cols4:
            fill(sheet, col, 1, [[lo(F.plain(func, f"A{i + 2}", *extra))] for i in range(n)], True)
            header4.append(name)
            for i, r in enumerate(rows4):
                ns, f = fields_of(r["ms"])
                expected4[i].append(exp(ns, f))
            col += 1
        fill(sheet, col, 1, [[ref.format_stamp(r["ms"] * NS_PER_MS, 8)] for r in rows4], False)
        tl = colname(col)
        fill(sheet, col + 1, 1, [[lo(F.let_formula("EMT_PARSE", f"{tl}{i + 2}"))] for i in range(n)], True)
        pl = colname(col + 1)
        fill(sheet, col + 2, 1, [[f"=ROUND(({pl}{i + 2}-DATE(1970;1;1))*86400000;0)"] for i in range(n)], True)
        header4 += ["text:stamp8", "parse serial", "parse unix ms"]
        for i, r in enumerate(rows4):
            expected4[i] += [ref.format_stamp(r["ms"] * NS_PER_MS, 8), None, str(r["ms"])]
        fill(sheet, 0, 0, [header4], False)
        doc.calculateAll()
        table4 = export_csv(doc, os.path.join(OUT, "vectors-1904.csv"))
        compare(table4, header4, expected4, "1904 date system")
        # recurrences give serials of the workbook's own date system
        # (in two cells each: one formula nested inside another exceeds LibreOffice's formula length)
        rc = [(F.plain("EMT_NTH_WEEKDAY_OF_QUARTER", 2026, 1, 3, 1), "2026@014"),
              (F.plain("EMT_NTH_WEEKDAY_OF_YEAR", 2026, -1, 7), "2026@370"),
              (F.plain("EMT_NEXT_QUARTERLY", "DATE(2026;12;10)+0.5", 3, 1), "2027@014")]
        for k, (f, _) in enumerate(rc):
            sheet.getCellByPosition(40, k).setFormula(lo(f))
            sheet.getCellByPosition(41, k).setFormula(lo(F.plain("EMT_DATE", f"AO{k + 1}")))
        doc.calculateAll()
        got = [sheet.getCellByPosition(41, k).getString() for k in range(len(rc))]
        note(got == [w for _, w in rc], "1904 date system: the recurrence functions return dates of that system", str(got))
        doc.close(True)

        # ---- strict parsing: parse_ok / parse_bad and a few of our own -----------------------
        doc = new_calc(desktop)
        sheet = doc.Sheets.getByIndex(0)
        shape = re.compile(r"\A([0-9]{4})(?:@|emt)([0-9]{3})(?:\.([0-9]{1,8}))?\Z")
        cases = []
        for c in vectors["parse_ok"]:
            m = shape.match(c["input"])
            ns = int(c["unix_ns"])
            if m and 1900 <= int(m.group(1)) <= 9999 and F.FIRST_UNIX_DAY <= ns // ref.NS_PER_DAY <= F.LAST_UNIX_DAY:
                cases.append((c["input"], str(earliest_ms((ns // ref.NS_PER_DAY) * MS, m.group(3) or "")), "parse_ok"))
            else:   # valid EMT, but outside what the spreadsheet formulas accept (other forms, years, >8 digits)
                cases.append((c["input"], "#N/A", "parse_ok (unsupported here)"))
        for s in vectors["parse_bad"]:
            cases.append((s, "#N/A", "parse_bad"))
        for s in ("2026@346.5341", "2026@346.123456789", "1900@058", "1899@100", "2026@346 ", "2026@346.", "2026EMT346",
                  "2026@34a", "2O26@346", "2026@346.53x", "", "2026", "20260@346", "2026@371", "2026@370.99999999",
              "1900@000", "9999@362", "9999@363", "9999@361"):
            want = "#N/A"
            if s in ("2026@346.5341", "2026@370.99999999", "1900@058", "9999@361"):
                y, d, fr = int(s[:4]), int(s[5:8]), (s.split(".")[1] if "." in s else "")
                want = str(earliest_ms((ref.year_start(y) + d) * MS, fr))
                if s == "1900@058":
                    want = "#N/A"     # 1900-02-27: before 1900-03-01, refused
            cases.append((s, want, "extra"))
        fill(sheet, 0, 0, [[c[0]] for c in cases], False)
        for k, form in enumerate(("let", "plain")):
            make = F.plain if form == "plain" else F.let_formula
            fill(sheet, 1 + 2 * k, 0, [[lo(make("EMT_PARSE", f"A{i + 1}"))] for i in range(len(cases))], True)
            pl = colname(1 + 2 * k)
            fill(sheet, 2 + 2 * k, 0, [[f"=ROUND(({pl}{i + 1}-DATE(1970;1;1))*86400000;0)"] for i in range(len(cases))], True)
        doc.calculateAll()
        bad = 0
        counts = {}
        for i, (text, want, kind) in enumerate(cases):
            counts[kind] = counts.get(kind, 0) + 1
            for k in (0, 1):
                cell = sheet.getCellByPosition(2 + 2 * k, i)
                got = cell.getString() if cell.getError() else str(int(cell.getValue()))
                if got != want:
                    bad += 1
                    print(f"     MISMATCH EMT_PARSE({text!r}) [{'let' if k == 0 else 'plain'}]: got {got!r}, expected {want!r}")
        note(counts.get("extra") == 19, "19 extra strict-parsing cases, including valid stamps of days outside the range")
        note(bad == 0, "strict parsing, LET and plain forms: " + ", ".join(f"{v} {k}" for k, v in sorted(counts.items())), f"{bad} mismatches")
        note(counts.get("parse_bad") == 41 and sum(v for k, v in counts.items() if k.startswith("parse_ok")) == 29,
             "all 41 parse_bad and all 29 parse_ok strings were presented")
        doc.close(True)

        draft6(desktop, vectors)
        draft7(desktop, vectors)

        # ---- floating-point traps ------------------------------------------------------------
        doc = new_calc(desktop)
        sheet = doc.Sheets.getByIndex(0)
        # every milliday of one day, with the serial computed IN the sheet as date + k/1000
        fill(sheet, 0, 0, [[f"=DATE(2026;12;10)+{k}/1000"] for k in range(1000)], True)
        fill(sheet, 1, 0, [[lo(F.plain("EMT_TIME", f"A{k + 1}", 3))] for k in range(1000)], True)
        fill(sheet, 2, 0, [[f'=TEXT(INT((A{k + 1}-INT(A{k + 1}))*1000);"000")&"emt"'] for k in range(1000)], True)
        # every whole second of one day, the way people build times: date + h/24 + m/1440 + s/86400
        secs = list(range(0, 86400, 7))
        fill(sheet, 4, 0, [[f"=DATE(2026;12;10)+{s // 3600}/24+{s // 60 % 60}/1440+{s % 60}/86400"] for s in secs], True)
        fill(sheet, 5, 0, [[lo(F.plain("EMT_STAMP", f"E{i + 1}", 8))] for i in range(len(secs))], True)
        fill(sheet, 6, 0, [[lo(F.plain("EMT_STAMP", f"TIME({s // 3600};{s // 60 % 60};{s % 60})+DATE(2026;12;10)", 5))] for s in secs], True)
        sheet.getCellByPosition(8, 0).setFormula(lo(F.plain("EMT_STAMP", "DATE(2026;12;10)+12/24+48/1440+57,6/86400".replace(",", "."), 3)))
        sheet.getCellByPosition(8, 1).setFormula(lo(F.plain("EMT_STAMP", "DATE(2027;1;1)", 0)))
        sheet.getCellByPosition(8, 2).setFormula(lo(F.plain("EMT_STAMP", "DATE(1900;2;28)", 0)))
        sheet.getCellByPosition(8, 3).setFormula(lo(F.plain("EMT_STAMP", "DATE(1900;3;1)", 0)))
        sheet.getCellByPosition(8, 4).setFormula(lo(F.plain("EMT_STAMP", "DATE(9999;12;31)+0.9999999999", 3)))
        sheet.getCellByPosition(8, 5).setFormula(lo(F.plain("EMT_STAMP", "DATE(9999;12;31)+0.99999999", 8)))
        sheet.getCellByPosition(8, 6).setFormula(lo(F.plain("EMT_STAMP", "DATE(2026;12;10)", 9)))
        sheet.getCellByPosition(8, 7).setFormula(lo(F.plain("EMT_TIME", "DATE(2026;12;10)", 2)))
        sheet.getCellByPosition(8, 8).setFormula(lo(F.plain("EMT_STAMP", "DATE(2026;12;10)-0.0000000001", 3)))
        doc.calculateAll()
        good = sum(1 for k in range(1000) if sheet.getCellByPosition(1, k).getString() == f"{k:03d}emt")
        naive_bad = sum(1 for k in range(1000) if sheet.getCellByPosition(2, k).getString() != f"{k:03d}emt")
        note(good == 1000, "date + k/1000 for all 1000 millidays gives exactly k", f"{good} of 1000")
        print(f"     (for comparison, the naive INT(fraction*1000) formula is wrong on {naive_bad} of those 1000 serials)")
        day0 = ref.days_from_civil(2026, 12, 10) * ref.NS_PER_DAY
        g8 = sum(1 for i, s in enumerate(secs) if sheet.getCellByPosition(5, i).getString() == ref.format_stamp(day0 + s * 10**9, 8))
        g5 = sum(1 for i, s in enumerate(secs) if sheet.getCellByPosition(6, i).getString() == ref.format_stamp(day0 + s * 10**9, 5))
        note(g8 == len(secs), "date + h/24 + m/1440 + s/86400 gives the exact 8-digit stamp of that second", f"{g8} of {len(secs)}")
        note(g5 == len(secs), "TIME(h;m;s) + date gives the exact 5-digit stamp of that second", f"{g5} of {len(secs)}")
        spots = [("2026@346.534", "12:48:57.6 is .534 exactly, not .533"), ("2026@368", "1 January 2027 is still week-year 2026"),
                 ("#N/A", "1900-02-28 is refused (before 1900-03-01)"), ("1900@059", "1900-03-01 is the first supported day"),
                 ("#N/A", "a serial that snaps to 10000-01-01 is refused"), (ref.format_stamp((ref.days_from_civil(9999, 12, 31) * MS + 86399999) * NS_PER_MS, 8), "last supported day, last millisecond"),
                 ("#N/A", "9 digits are refused"), ("#N/A", "a time alone needs at least 3 digits"),
                 ("2026@346.000", "a serial 8.6 microseconds before midnight snaps to midnight (nearest millisecond)")]
        for i, (want, why) in enumerate(spots):
            got = sheet.getCellByPosition(8, i).getString()
            note(got == want, f"spot check: {why}", f"got {got}")
        doc.close(True)
    finally:
        try:
            desktop.terminate()
        except Exception:
            pass
        proc.wait(timeout=60)
    print()
    if failures:
        print(f"{len(failures)} CHECK(S) FAILED")
        return 1
    print("ALL SPREADSHEET CHECKS PASSED")
    return 0


if __name__ == "__main__":
    sys.exit(main())
