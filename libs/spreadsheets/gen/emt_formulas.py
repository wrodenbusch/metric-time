#!/usr/bin/env python3
"""Single source of truth for the Earth Metric Time spreadsheet formulas.

Every function is defined once, as a list of named steps. From that this module produces
  * a plain single-cell formula (steps substituted into each other; no LET, no LAMBDA),
    for LibreOffice Calc and for Excel 2013 or later;
  * a LET(...) formula, the body of the Excel 365 LAMBDA;
  * the LAMBDA definitions file for Excel's Name Manager / Advanced Formula Environment.

Run it to regenerate the committed text files:

    python3 gen/emt_formulas.py            # writes formulas.md and excel-lambdas.txt

The arithmetic, and why it is exact:

  tms   = ROUND(serial * 86400000, 0)   the instant snapped to the NEAREST MILLISECOND, as a
                                        whole number of ms since 1899-12-30 (exact in a double)
  dser  = INT(tms / 86400000)           whole days (the date serial)
  msod  = tms - dser * 86400000         milliseconds of the day, 0 .. 86 399 999
  digits of the day fraction            INT(msod * 10^(p-5) / 864)      for p >= 5
                                        INT(msod / (864 * 10^(5-p)))    for p <  5
                                        (10^p / 86 400 000 reduced by 10^5, so that every
                                        numerator stays far below 2^53 and INT never sees a
                                        quotient within rounding distance of a whole number)

Everything after the snap is integer arithmetic on doubles and is exact. Fractions are
truncated, never rounded; the only rounding is the snap to the millisecond, which is what
absorbs binary floating-point noise in the serial (a serial near 46000 is only precise to
about 0.6 microseconds).
"""
import os
import re
import sys

MS_PER_DAY = 86400000
FIRST_UNIX_DAY = -25508    # 1900-03-01 (serial 61): from here Excel and LibreOffice serials agree
LAST_UNIX_DAY = 2932896    # 9999-12-31 (serial 2958465)
MAX_DIGITS = 8

# Steps shared by the formatting functions. Order matters (later steps use earlier ones).
COMMON = [
    ("tms", "ROUND(serial*86400000,0)"),
    ("dser", "INT(tms/86400000)"),
    ("msod", "tms-dser*86400000"),
    # days since 1970-01-01, found through DATE() so that the formulas are the same in the
    # 1900 and the 1904 date system
    ("uday", "dser-DATE(1970,1,1)"),
    ("wkd", "MOD(uday+3,7)"),
    ("wkn", "ISOWEEKNUM(dser)-1"),
    ("wyr", "YEAR(dser-wkd+3)"),
    ("dnum", "wkn*7+wkd"),
    ("fdig", 'TEXT(INT(msod*10^MAX(digits-5,0)/(864*10^MAX(5-digits,0))),REPT("0",digits))'),
    # 1900-03-01 .. 9999-12-31
    ("okser", "AND(uday>=-25508,uday<=2932896)"),
    ("okdig", "AND(digits>=0,digits<=8,digits=INT(digits))"),
    ("okdigt", "AND(digits>=3,digits<=8,digits=INT(digits))"),
]

PARSE_STEPS = [
    # the restricted form 2026emt346.534 is accepted as well
    ("ptxt", 'IF(EXACT(MID(stamp,5,3),"emt"),REPLACE(stamp,5,3,"@"),stamp)'),
    ("plen", "LEN(ptxt)"),
    ("pfl", "MAX(plen-9,0)"),
    ("ytxt", "LEFT(ptxt,4)"),
    ("dtxt", "MID(ptxt,6,3)"),
    ("ftxt", "MID(ptxt,10,8)"),
    # shape: YYYY@DDD or YYYY@DDD.F with 1 to 8 fraction digits; ASCII digits only
    # (TEXT(VALUE(x), zeros) reproduces x only when x is nothing but digits)
    ("pshape", 'AND(OR(plen=8,AND(plen>=10,plen<=17)),EXACT(MID(ptxt,5,1),"@"),'
               'IF(plen>8,EXACT(MID(ptxt,9,1),"."),TRUE),'
               'IFERROR(EXACT(TEXT(VALUE(ytxt),"0000"),ytxt),FALSE),'
               'IFERROR(EXACT(TEXT(VALUE(dtxt),"000"),dtxt),FALSE),'
               'IF(plen>9,IFERROR(EXACT(TEXT(VALUE(ftxt),REPT("0",pfl)),ftxt),FALSE),TRUE))'),
    ("pwy", "VALUE(ytxt)"),
    ("pday", "VALUE(dtxt)"),
    ("pfr", "IF(plen>9,VALUE(ftxt),0)"),
    # 28 December always lies in the last week of its week-year (and is never before
    # 1900-03-01 for years from 1900 on, which keeps Excel's 1900 leap-year bug out of it)
    ("declast", "DATE(pwy,12,28)"),
    ("nwk", "ISOWEEKNUM(declast)"),
    ("udec", "declast-DATE(1970,1,1)"),
    ("ystart", "declast-MOD(udec+3,7)-7*(nwk-1)"),
    ("puday", "ystart+pday-DATE(1970,1,1)"),
    # the written value names the interval [pfr, pfr+1) / 10^pfl day. In units of
    # 1/10^pk millisecond that is [pa, pa+pw): take the earliest whole millisecond inside,
    # or the floor of the start if there is none (possible only with 8 digits)
    ("pk", "MAX(pfl-5,0)"),
    ("pw", "864*10^MAX(5-pfl,0)"),
    ("pa", "pfr*pw"),
    ("pc", "INT((pa+10^pk-1)/10^pk)"),
    ("pms", "IF(pc*10^pk<pa+pw,pc,INT(pa/10^pk))"),
    ("pok", "IF(pshape,IF(AND(pwy>=1900,pwy<=9999),"
            "AND(pday<=nwk*7-1,puday>=-25508,puday<=2932896),FALSE),FALSE)"),
]

# Step names must never look like cell references (letters followed by digits): LET would
# reject them. They are checked when this module is loaded.
for _name, _ in COMMON + PARSE_STEPS:
    assert re.fullmatch(r"[a-z]+", _name), _name

# name, parameters [(name, default or None)], steps used as guards, result expression, summary
FUNCTIONS = [
    ("EMT_STAMP", [("serial", None), ("digits", 5)], ["okser", "okdig"],
     'TEXT(wyr,"0000")&"@"&TEXT(dnum,"000")&IF(digits>0,"."&fdig,"")',
     "Stamp text, e.g. 2026@346.53412 (digits 0 to 8; 0 gives the date)"),
    ("EMT_DATE", [("serial", None)], ["okser"],
     'TEXT(wyr,"0000")&"@"&TEXT(dnum,"000")',
     "Date text, e.g. 2026@346"),
    ("EMT_TIME", [("serial", None), ("digits", 3)], ["okser", "okdigt"],
     'LEFT(fdig,3)&IF(digits>3,"."&MID(fdig,4,5),"")&"emt"',
     "Time alone, e.g. 534emt or 534.12emt (digits 3 to 8)"),
    ("EMT_MJD", [("serial", None), ("digits", 5)], ["okser", "okdig"],
     '"mjd"&TEXT(uday+40587,"0")&IF(digits>0,"."&fdig,"")',
     "Modified Julian Date text, e.g. mjd61384.53412"),
    ("EMT_RESTRICTED", [("serial", None), ("digits", 5)], ["okser", "okdig"],
     'TEXT(wyr,"0000")&"emt"&TEXT(dnum,"000")&IF(digits>0,"."&fdig,"")',
     "Restricted form for places where @ is forbidden, e.g. 2026emt346.53412"),
    ("EMT_WEEK_YEAR", [("serial", None)], ["okser"], "wyr",
     "Week-year (the ISO 8601 week-numbering year; NOT the calendar year)"),
    ("EMT_DAY", [("serial", None)], ["okser"], "dnum",
     "Day of the week-year, counted from 0 (0 to 363, or to 370 in a long year)"),
    ("EMT_WEEKDAY", [("serial", None)], ["okser"], "wkd",
     "Weekday, 0 = Monday ... 6 = Sunday"),
    ("EMT_WEEK", [("serial", None)], ["okser"], "wkn",
     "Week of the week-year, counted from 0 (ISO week number minus 1)"),
    ("EMT_QUARTER", [("serial", None)], ["okser"], "INT(dnum/91)",
     "Quarter 0 to 3; 4 means the leap week, which belongs to no quarter"),
    ("EMT_LEAP_WEEK", [("serial", None)], ["okser"], "dnum>=364",
     "TRUE on the seven days of a leap week (days 364 to 370)"),
    ("EMT_LONG_YEAR", [("serial", None)], ["okser"], "ISOWEEKNUM(DATE(wyr,12,28))=53",
     "TRUE when the week-year has 371 days"),
    ("EMT_MJD_DAY", [("serial", None)], ["okser"], "ROUND(uday+40587,0)",
     "Modified Julian Day number (a whole number)"),
    ("EMT_MILLIDAYS", [("serial", None)], ["okser"], "INT(msod/86400)",
     "Millidays elapsed, 0 to 999, as a number (truncated)"),
    ("EMT_PARSE", [("stamp", None)], ["pok"], "ystart+pday+pms/86400000",
     "Stamp text (or restricted form) to a serial: the earliest millisecond the text names"),
]

_TOKEN = re.compile(r'"[^"]*"|[A-Za-z_][A-Za-z0-9_.]*|.', re.S)


def _tokens(expr):
    return _TOKEN.findall(expr)


def _steps_for(name):
    return dict(PARSE_STEPS if name == "EMT_PARSE" else COMMON)


def _used(expr, steps, acc):
    for tok in _tokens(expr):
        if tok in steps and tok not in acc:
            _used(steps[tok], steps, acc)
            acc.append(tok)
    return acc


def spec(name):
    for f in FUNCTIONS:
        if f[0] == name:
            return f
    raise KeyError(name)


def guarded(name):
    """The result expression wrapped in its range/validity guard (#N/A when not satisfied)."""
    _, _, guards, result, _ = spec(name)
    cond = guards[0] if len(guards) == 1 else "AND(" + ",".join(guards) + ")"
    return f"IF({cond},{result},NA())"


def expand(expr, steps, args):
    """Substitute steps and arguments until only spreadsheet functions and literals remain."""
    out = []
    for tok in _tokens(expr):
        if tok in args:
            out.append(str(args[tok]))
        elif tok in steps:
            out.append("(" + expand(steps[tok], steps, args) + ")")
        else:
            out.append(tok)
    return "".join(out)


def plain(name, *args):
    """Plain formula (no LET/LAMBDA) with the given argument texts, e.g. plain('EMT_STAMP', 'A2', 3)."""
    _, params, _, _, _ = spec(name)
    values = {}
    for i, (pname, default) in enumerate(params):
        if i < len(args):
            # anything but a plain cell reference or number is parenthesised before substitution
            arg = str(args[i])
            values[pname] = arg if re.fullmatch(r"\$?[A-Za-z]{1,3}\$?[0-9]+|[0-9.]+", arg) else f"({arg})"
        elif default is not None:
            values[pname] = default
        else:
            raise TypeError(f"{name} needs {pname}")
    return "=" + expand(guarded(name), _steps_for(name), values)


def let_body(name):
    """LET(...) expression over the parameter names: the body of the Excel LAMBDA."""
    steps = _steps_for(name)
    body = guarded(name)
    order = _used(body, steps, [])
    return "LET(" + ",".join(f"{s},{steps[s]}" for s in order) + "," + body + ")"


def let_formula(name, *args):
    """A LET formula with the arguments bound first; used to execute the LAMBDA bodies where LAMBDA itself is unavailable."""
    _, params, _, _, _ = spec(name)
    binds = []
    for i, (pname, default) in enumerate(params):
        binds.append(f"{pname},{args[i] if i < len(args) else default}")
    return "=LET(" + ",".join(binds) + "," + let_body(name)[4:]


def excel_lambda(name):
    _, params, _, _, _ = spec(name)
    plist, pre = [], []
    for pname, default in params:
        if default is None:
            plist.append(pname)
        else:   # optional argument with a default
            plist.append(f"[{pname}_opt]")
            pre.append(f"{pname},IF(ISOMITTED({pname}_opt),{default},{pname}_opt)")
    body = let_body(name)
    if pre:
        body = "LET(" + ",".join(pre) + "," + body[4:]
    return f"LAMBDA({','.join(plist)},{body})"


def to_semicolons(formula):
    """The same formula with ; as the argument separator (LibreOffice API form, and locales using a decimal comma)."""
    return "".join(";" if t == "," else t for t in _tokens(formula))


def write_files(directory):
    lines = [
        "# Earth Metric Time — plain spreadsheet formulas",
        "",
        "Generated by `gen/emt_formulas.py`; do not edit by hand. `A2` holds a date-time serial in **UTC**",
        "(either date system). Paste a formula as it is; change `A2` to your cell. Where your locale uses a",
        "comma as the decimal marker, replace the `,` argument separators with `;` (LibreOffice and Excel",
        "do this for you when a workbook is opened, not when text is pasted).",
        "",
        "Every formula returns `#N/A` outside 1900-03-01 … 9999-12-31 or for an unsupported digit count.",
        "For a different number of fraction digits use the `LET` form below or the generator.",
        "",
    ]
    table = [
        ("EMT_STAMP", ("A2", 3)), ("EMT_STAMP", ("A2", 5)), ("EMT_STAMP", ("A2", 8)), ("EMT_DATE", ("A2",)),
        ("EMT_TIME", ("A2", 3)), ("EMT_TIME", ("A2", 5)), ("EMT_MJD", ("A2", 5)), ("EMT_RESTRICTED", ("A2", 3)),
        ("EMT_WEEK_YEAR", ("A2",)), ("EMT_DAY", ("A2",)), ("EMT_WEEKDAY", ("A2",)), ("EMT_WEEK", ("A2",)),
        ("EMT_QUARTER", ("A2",)), ("EMT_LEAP_WEEK", ("A2",)), ("EMT_LONG_YEAR", ("A2",)),
        ("EMT_MJD_DAY", ("A2",)), ("EMT_MILLIDAYS", ("A2",)), ("EMT_PARSE", ("A2",)),
    ]
    for name, args in table:
        summary = spec(name)[4]
        label = name + "(" + ", ".join(str(a) for a in args) + ")"
        lines += [f"## {label}", "", summary + ("; here `A2` holds the stamp text" if name == "EMT_PARSE" else "") + ".",
                  "", "```", plain(name, *args), "```", ""]
    lines += ["## The same as LET formulas (Excel 365, LibreOffice 24.8 or later)", "",
              "Shorter and with the digit count as an ordinary argument: change the first bindings.", ""]
    for name, args in [("EMT_STAMP", ("A2", 5)), ("EMT_TIME", ("A2", 3)), ("EMT_MJD", ("A2", 5)), ("EMT_PARSE", ("A2",))]:
        lines += [f"### {name}", "", "```", let_formula(name, *args), "```", ""]
    with open(os.path.join(directory, "formulas.md"), "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines))

    out = [
        "// Earth Metric Time — named LAMBDA functions for Excel 365.",
        "// Generated by gen/emt_formulas.py; do not edit by hand.",
        "//",
        "// Advanced Formula Environment (Excel Labs add-in): paste this whole file into the Modules editor.",
        "// Name Manager: for each function create a name (the text before '=') and paste the text between",
        "// '=' and the final ';' into 'Refers to', preceded by '='.",
        "//",
        "// serial is a date-time in UTC, in whichever date system (1900 or 1904) the workbook uses.",
        "// Results are #N/A outside 1900-03-01 .. 9999-12-31.",
        "",
    ]
    for name, params, _, _, summary in FUNCTIONS:
        sig = ", ".join(p if d is None else f"[{p}={d}]" for p, d in params)
        out += [f"// {name}({sig}): {summary}", f"{name} = {excel_lambda(name)};", ""]
    with open(os.path.join(directory, "excel-lambdas.txt"), "w", encoding="utf-8") as fh:
        fh.write("\n".join(out))


if __name__ == "__main__":
    target = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
    write_files(target)
    print("wrote formulas.md and excel-lambdas.txt to", os.path.abspath(target))
