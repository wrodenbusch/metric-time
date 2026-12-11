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
    # 1-based display labels (SPEC 3a); the 0-based fields above stay for arithmetic
    ("lwk", "dnum>=364"),
    ("isowk", "wkn+1"),
    ("wdn", 'CHOOSE(wkd+1,"Monday","Tuesday","Wednesday","Thursday","Friday","Saturday","Sunday")'),
    ("qnum", "INT(dnum/91)+1"),
    ("woq", "INT(MOD(dnum,91)/7)+1"),
    ("ytx", 'TEXT(wyr,"0000")'),
    # draft 7: optional four-week moons, 1-13, and the day of the moon, 1-28 (none in the leap week)
    ("moonx", "INT(dnum/28)+1"),
    ("dom", "MOD(dnum,28)+1"),
    # English ordinals for 1..53: 1st 2nd 3rd 4th ... 11th 12th 13th ... 21st 22nd 23rd ...
    # (CHOOSE fails for 0 and for 4..9, and IFERROR turns that into "th")
    ("ordq", 'woq&IF(AND(woq>=10,woq<=20),"th",IFERROR(CHOOSE(MOD(woq,10),"st","nd","rd"),"th"))'),
    ("ordw", 'isowk&IF(AND(isowk>=10,isowk<=20),"th",IFERROR(CHOOSE(MOD(isowk,10),"st","nd","rd"),"th"))'),
    # style names are matched exactly (lower case), the same in Excel and LibreOffice
    ("okstyle", 'OR(EXACT(style,"day"),EXACT(style,"quarter"),EXACT(style,"season"),EXACT(style,"year"),'
                'EXACT(style,"week"),EXACT(style,"display"),EXACT(style,"moon"))'),
    # recurrences: the next nth weekday of a quarter after the instant
    ("okwd", "AND(isowd>=1,isowd<=7,isowd=INT(isowd))"),
    ("oknq", "AND(nth<>0,nth>=-13,nth<=13,nth=INT(nth))"),
    ("nk", "IF(nth>0,nth-1,13+nth)*7+isowd-1"),
    ("nqn", "IF(dnum<nk,1,INT((dnum-nk)/91)+2)"),
    ("nylen", "IF(ISOWEEKNUM(DATE(wyr,12,28))=53,371,364)"),
    ("rn", "dser-dnum+IF(nqn<=4,(nqn-1)*91+nk,nylen+nk)"),
    ("okrn", "rn-DATE(1970,1,1)<=2932896"),
]

# Steps of the functions that start from a week-year rather than a date-time.
YEAR_STEPS = [
    ("okyr", "AND(weekyear>=1900,weekyear<=9999,weekyear=INT(weekyear))"),
    ("okwd", "AND(isowd>=1,isowd<=7,isowd=INT(isowd))"),
    ("okq", "AND(quarter>=1,quarter<=4,quarter=INT(quarter))"),
    ("oknq", "AND(nth<>0,nth>=-13,nth<=13,nth=INT(nth))"),
    ("ydec", "DATE(weekyear,12,28)"),
    ("ynwk", "ISOWEEKNUM(ydec)"),
    ("ystart", "ydec-MOD(ydec-DATE(1970,1,1)+3,7)-7*(ynwk-1)"),
    ("okny", "AND(nth<>0,nth>=-ynwk,nth<=ynwk,nth=INT(nth))"),
    ("rq", "ystart+(quarter-1)*91+IF(nth>0,nth-1,13+nth)*7+isowd-1"),
    ("ry", "ystart+IF(nth>0,nth-1,ynwk+nth)*7+isowd-1"),
    ("okrq", "AND(rq-DATE(1970,1,1)>=-25508,rq-DATE(1970,1,1)<=2932896)"),
    ("okry", "AND(ry-DATE(1970,1,1)>=-25508,ry-DATE(1970,1,1)<=2932896)"),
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

# Durations (SPEC 3b). A spreadsheet duration is a number of days; like an instant it is snapped to
# the nearest millisecond, then truncated toward zero in exact integer arithmetic. With E = digits +
# the unit's power of ten, the count of units is |ms| * 10^E / 86 400 000, computed as
# |ms| * 10^max(E-5,0) / (864 * 10^max(5-E,0)) with the numerator kept below 10^15 (#N/A beyond).
DIX_AUTO = "IF(dabs>=86400000,1,IF(dabs>=8640000,2,IF(dabs>=864000,3,IF(dabs>=86400,4,5))))"
DNAME_SHORT = 'IF(dix=1,IF(done,"day","days"),CHOOSE(dix,"","deci","centi","milli","micro"))'
DNAME_FORMAL = 'CHOOSE(dix,"day","deciday","centiday","milliday","microday")&IF(done,"","s")'
DUR_SYMBOLS = {"d": 1, "dd": 2, "cd": 3, "md": 4, "ud": 5, "µd": 5}

DUR_STEPS = [
    ("dms", "ROUND(dur*86400000,0)"),
    ("dabs", "ABS(dms)"),
    ("okdu", 'OR(EXACT(unit,"d"),EXACT(unit,"dd"),EXACT(unit,"cd"),EXACT(unit,"md"),EXACT(unit,"ud"),EXACT(unit,"µd"))'),
    ("okwu", 'OR(EXACT(unit,"auto"),okdu)'),
    ("okws", 'OR(EXACT(style,"short"),EXACT(style,"formal"))'),
    ("okdd", "AND(digits>=0,digits<=15,digits=INT(digits))"),
    # the unit as 1..5 (d, dd, cd, md, ud); "auto" picks the largest unit holding one whole
    ("dix", 'IF(EXACT(unit,"auto"),' + DIX_AUTO + ',IF(EXACT(unit,"d"),1,IF(EXACT(unit,"dd"),2,IF(EXACT(unit,"cd"),3,'
            'IF(EXACT(unit,"md"),4,5)))))'),
    ("dunit", 'CHOOSE(dix,"d","dd","cd","md","ud")'),
    ("dee", "digits+CHOOSE(dix,0,1,2,3,6)"),
    ("dval", "dabs*10^MAX(dee-5,0)"),
    ("okbig", "dval<10^15"),
    ("dcnt", "INT(dval/(864*10^MAX(5-dee,0)))"),
    ("dwhole", "INT(dcnt/10^digits)"),
    ("dtxt", 'IF(AND(dms<0,dcnt>0),"-","")&TEXT(dwhole,"0")'
             '&IF(digits>0,"."&TEXT(dcnt-dwhole*10^digits,REPT("0",digits)),"")'),
    # the written number is exactly 1 or -1
    ("done", "AND(digits=0,dcnt=1)"),
    ("dname", 'IF(EXACT(style,"short"),' + DNAME_SHORT + ',' + DNAME_FORMAL + ')'),
    ("okus", 'OR(EXACT(symbol,"d"),EXACT(symbol,"dd"),EXACT(symbol,"cd"),EXACT(symbol,"md"),EXACT(symbol,"ud"),'
             'EXACT(symbol,"µd"))'),
]

# The written-out forms of SPEC 3a, one expression per style. EMT_WORDS chooses among them; a
# plain formula for one fixed style contains only that style's expression.
WORDS_STYLES = [
    ("day", 'ytx&" day "&TEXT(dnum,"000")'),
    ("display", 'wdn&IF(lwk," · leap week"," · week "&isowk&" · Q"&qnum)'),
    ("quarter", 'IF(lwk,"leap "&wdn&" "&ytx,"the "&ordq&" "&wdn&" of Q"&qnum&" "&ytx)'),
    ("season", 'IF(lwk,"leap "&wdn&" "&ytx,"the "&ordq&" "&wdn&" of "'
               '&CHOOSE(qnum,"Winter","Spring","Summer","Fall")&" "&ytx)'),
    ("year", '"the "&ordw&" "&wdn&" of "&ytx'),
    ("week", 'wdn&" of week "&isowk&", "&ytx'),
    ("moon", 'IF(lwk,"leap "&wdn&" "&ytx,"moon "&moonx&", day "&dom&", "&ytx)'),
]


def _words_chain():
    out = WORDS_STYLES[-1][1]
    for style, expr in reversed(WORDS_STYLES[:-1]):
        out = f'IF(EXACT(style,"{style}"),{expr},{out})'
    return out


# Step names must never look like cell references (letters followed by digits): LET would
# reject them. They are checked when this module is loaded.
for _name, _ in COMMON + PARSE_STEPS + YEAR_STEPS + DUR_STEPS:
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
    # ---- draft 6: 1-based labels, dates in words, recurrences (SPEC 3a) ----
    ("EMT_ISO_WEEK", [("serial", None)], ["okser"], "isowk",
     "Week of the week-year counted from 1 (1 to 53): the ISO 8601 week number, for display"),
    ("EMT_ISO_WEEKDAY", [("serial", None)], ["okser"], "wkd+1",
     "Weekday counted from 1: 1 = Monday ... 7 = Sunday"),
    ("EMT_QUARTER_NUMBER", [("serial", None)], ["okser"], 'IF(lwk,"",qnum)',
     "Quarter counted from 1 (1 to 4), for display; empty text in the leap week, which has no quarter"),
    ("EMT_WEEK_OF_QUARTER", [("serial", None)], ["okser"], 'IF(lwk,"",woq)',
     "Week of the quarter counted from 1 (1 to 13); empty text in the leap week"),
    ("EMT_WEEKDAY_NAME", [("serial", None)], ["okser"], "wdn",
     "Weekday name in English, e.g. Thursday"),
    ("EMT_WORDS", [("serial", None), ("style", '"quarter"')], ["okser", "okstyle"], "WORDS_RESULT",
     'The date in words, e.g. the 11th Thursday of Q4 2026; style "quarter" (default), "season", "year", '
     '"week", "day" or "display"'),
    # ---- draft 7: moons, units of duration, durations in words (SPEC 3a, 3b) ----
    ("EMT_MOON", [("serial", None)], ["okser"], 'IF(lwk,"",moonx)',
     "Moon counted from 1 (1 to 13), four weeks each; empty text in the leap week, which has no moon"),
    ("EMT_DAY_OF_MOON", [("serial", None)], ["okser"], 'IF(lwk,"",dom)',
     "Day of the moon counted from 1 (1 to 28); empty text in the leap week"),
    ("EMT_DURATION", [("dur", None), ("unit", '"d"'), ("digits", 3)], ["AND(okdu,okdd)", "okbig"],
     "dtxt&dunit",
     'A duration in days written in units: "d" (default), "dd", "cd", "md" or "ud", e.g. 0.062d or 2cd; '
     "truncated toward zero"),
    ("EMT_DURATION_WORDS", [("dur", None), ("unit", '"auto"'), ("style", '"short"'), ("digits", 0)],
     ["AND(okwu,okws,okdd)", "okbig"], 'dtxt&" "&dname',
     'A duration in days in words, e.g. 2 centi (style "short", default) or 2 centidays ("formal"); unit "auto" '
     "(default: the largest unit holding one whole) or a symbol"),
    ("EMT_UNIT", [("symbol", None)], ["okus"],
     'IF(EXACT(symbol,"d"),1,IF(EXACT(symbol,"dd"),1/10,IF(EXACT(symbol,"cd"),1/100,IF(EXACT(symbol,"md"),1/1000,1/1000000))))',
     'The size of a unit of duration as a spreadsheet duration in days: "d", "dd", "cd", "md" or "ud"'),
    ("EMT_NTH_WEEKDAY_OF_QUARTER", [("weekyear", None), ("quarter", None), ("nth", None), ("isowd", None)],
     ["okyr", "AND(okq,oknq,okwd)", "okrq"], "rq",
     "Date (a serial, at 00:00) of the nth (1 to 13, or -1 to -13 from the end) weekday (1 = Monday) of a quarter (1 to 4)"),
    ("EMT_NTH_WEEKDAY_OF_YEAR", [("weekyear", None), ("nth", None), ("isowd", None)],
     ["okyr", "AND(okny,okwd)", "okry"], "ry",
     "Date (a serial, at 00:00) of the nth (1 to 52 or 53, or negative from the end) weekday (1 = Monday) of a week-year"),
    ("EMT_NEXT_QUARTERLY", [("serial", None), ("nth", None), ("isowd", None)],
     ["okser", "AND(oknq,okwd)", "okrn"], "rn",
     "Date (a serial, at 00:00) of the next nth weekday of a quarter strictly after the instant"),
]

_TOKEN = re.compile(r'"[^"]*"|[A-Za-z_][A-Za-z0-9_.]*|.', re.S)


FUNCTIONS = [f if f[3] != "WORDS_RESULT" else f[:3] + (_words_chain(),) + f[4:] for f in FUNCTIONS]


def _tokens(expr):
    return _TOKEN.findall(expr)


def _steps_for(name):
    if name == "EMT_PARSE":
        return dict(PARSE_STEPS)
    if name in ("EMT_NTH_WEEKDAY_OF_QUARTER", "EMT_NTH_WEEKDAY_OF_YEAR"):
        return dict(YEAR_STEPS)
    if name in ("EMT_DURATION", "EMT_DURATION_WORDS", "EMT_UNIT"):
        return dict(DUR_STEPS)
    return dict(COMMON)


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
    """The result expression wrapped in its range/validity guards (#N/A when one is not satisfied).
    The guards are nested, so that a later guard is evaluated only when the earlier ones hold
    (DATE() of an invalid week-year would otherwise turn #N/A into another error)."""
    _, _, guards, result, _ = spec(name)
    out = result
    for cond in reversed(guards):
        out = f"IF({cond},{out},NA())"
    return out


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
    if name == "EMT_WORDS" and len(args) > 1 and re.fullmatch(r'"[a-z]+"', str(args[1])):
        style = str(args[1]).strip('"')
        expr = dict(WORDS_STYLES).get(style)
        if expr is None:
            raise ValueError(f"unknown style {style}")
        return "=" + expand(f"IF(okser,{expr},NA())", _steps_for(name), {"serial": str(args[0])})
    steps = _steps_for(name)
    if name in ("EMT_DURATION", "EMT_DURATION_WORDS"):
        # a literal unit or style is decided here, so that the plain formula holds only that branch
        lit = dict(zip([p for p, _ in params], [str(a) for a in args]))
        unit = lit.get("unit", params[1][1]).strip('"') if re.fullmatch(r'"[^"]*"', lit.get("unit", params[1][1])) else None
        if unit == "auto":
            steps["dix"] = DIX_AUTO
        elif unit in DUR_SYMBOLS:
            steps["dix"] = str(DUR_SYMBOLS[unit])
        if name == "EMT_DURATION_WORDS":
            style = lit.get("style", params[2][1])
            if style == '"short"':
                steps["dname"] = DNAME_SHORT
            elif style == '"formal"':
                steps["dname"] = DNAME_FORMAL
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
    return "=" + expand(guarded(name), steps, values)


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
            # an omitted argument and an empty cell both mean the default
            pre.append(f"{pname},IF(ISOMITTED({pname}_opt),{default},IF(ISBLANK({pname}_opt),{default},{pname}_opt))")
    body = let_body(name)
    if pre:
        body = "LET(" + ",".join(pre) + "," + body[4:]
    return f"LAMBDA({','.join(plist)},{body})"


def to_semicolons(formula):
    """The same formula with ; as the argument separator (LibreOffice API form, and locales using a decimal comma)."""
    return "".join(";" if t == "," else t for t in _tokens(formula))


PROJECT_URL = "https://github.com/wrodenbusch/metric-time"
LICENCE = "SPDX-License-Identifier: MIT OR Apache-2.0"

# What formulas.md lists: (function, arguments, example result for 2026-12-10 12:48:57.6 UTC)
LISTING = [
    ("EMT_STAMP", ("A2", 3), "2026@346.534"), ("EMT_STAMP", ("A2", 5), "2026@346.53400"),
    ("EMT_STAMP", ("A2", 8), "2026@346.53400000"), ("EMT_DATE", ("A2",), "2026@346"),
    ("EMT_TIME", ("A2", 3), "534emt"), ("EMT_TIME", ("A2", 5), "534.00emt"), ("EMT_MJD", ("A2", 5), "mjd61384.53400"),
    ("EMT_RESTRICTED", ("A2", 3), "2026emt346.534"),
    ("EMT_WEEK_YEAR", ("A2",), "2026"), ("EMT_DAY", ("A2",), "346"), ("EMT_WEEKDAY", ("A2",), "3"),
    ("EMT_WEEK", ("A2",), "49"), ("EMT_QUARTER", ("A2",), "3"), ("EMT_LEAP_WEEK", ("A2",), "FALSE"),
    ("EMT_LONG_YEAR", ("A2",), "TRUE"), ("EMT_MJD_DAY", ("A2",), "61384"), ("EMT_MILLIDAYS", ("A2",), "534"),
    ("EMT_ISO_WEEK", ("A2",), "50"), ("EMT_ISO_WEEKDAY", ("A2",), "4"), ("EMT_QUARTER_NUMBER", ("A2",), "4"),
    ("EMT_WEEK_OF_QUARTER", ("A2",), "11"), ("EMT_WEEKDAY_NAME", ("A2",), "Thursday"),
    ("EMT_WORDS", ("A2", '"quarter"'), "the 11th Thursday of Q4 2026"),
    ("EMT_WORDS", ("A2", '"season"'), "the 11th Thursday of Fall 2026"),
    ("EMT_WORDS", ("A2", '"year"'), "the 50th Thursday of 2026"),
    ("EMT_WORDS", ("A2", '"week"'), "Thursday of week 50, 2026"),
    ("EMT_WORDS", ("A2", '"day"'), "2026 day 346"),
    ("EMT_WORDS", ("A2", '"display"'), "Thursday · week 50 · Q4"),
    ("EMT_WORDS", ("A2", '"moon"'), "moon 13, day 11, 2026"),
    ("EMT_MOON", ("A2",), "13"), ("EMT_DAY_OF_MOON", ("A2",), "11"),
    ("EMT_NEXT_QUARTERLY", ("A2", 3, 1), "the serial of 2027-01-18, which EMT_DATE shows as 2027@014"),
    ("EMT_NTH_WEEKDAY_OF_QUARTER", (2026, 1, 3, 1), "the serial of 2026-01-12, which EMT_DATE shows as 2026@014"),
    ("EMT_NTH_WEEKDAY_OF_YEAR", (2026, 50, 4), "the serial of 2026-12-10, which EMT_DATE shows as 2026@346"),
    ("EMT_PARSE", ("A2",), "the serial of 2026-12-10 12:48:57.600 for the text 2026@346.534"),
    ("EMT_DURATION", ("B2", '"cd"', 2), "2.08cd, when B2 holds the duration 30 minutes"),
    ("EMT_DURATION", ("B2", '"d"', 3), "0.020d, when B2 holds 30 minutes"),
    ("EMT_DURATION_WORDS", ("B2", '"auto"', '"short"', 0), "2 centi, when B2 holds 30 minutes"),
    ("EMT_DURATION_WORDS", ("B2", '"auto"', '"formal"', 0), "2 centidays, when B2 holds 30 minutes"),
    ("EMT_UNIT", ('"cd"',), "0.01 (one centiday, 14 min 24 s, as a duration in days)"),
]


def write_files(directory):
    lines = [
        "# Earth Metric Time — plain spreadsheet formulas",
        "",
        f"Generated by `gen/emt_formulas.py`; do not edit by hand. {LICENCE}; {PROJECT_URL}",
        "",
        "**How to use them.** Your date-times (in **UTC**, either date system) are in column A. Paste a",
        "formula into row 2 of an empty column and copy it down: the references follow. If your dates are in",
        "another column, use Find & Replace on `A2` within the cell, or use a `LET` form (end of this file),",
        "where the cell appears once. If you have Excel 365 or LibreOffice 24.8 or later, the `LET` forms are",
        "shorter; Excel 365 users can also install the named functions in `excel-lambdas.txt`.",
        "",
        "**Other languages.** Where your locale uses a comma as the decimal marker, replace the `,` argument",
        "separators with `;`. In a non-English Excel or LibreOffice, pasted formulas also need the localised",
        "function names (`WENN` for `IF`, ...). The easiest route is to open `workbook/emt-demo.xlsx` or",
        "`.ods` and copy the cells from there (files store language-neutral names); LibreOffice users can",
        "switch on *Tools ▸ Options ▸ LibreOffice Calc ▸ Formula ▸ Use English function names*. (Expected",
        "behaviour from the documentation; untested in Excel.)",
        "",
        "Every formula returns `#N/A` outside 1900-03-01 … 9999-12-31 or for an unsupported argument.",
        "Weeks, weekdays and quarters exist twice: counted from 0 for arithmetic (`EMT_WEEK`, `EMT_WEEKDAY`,",
        "`EMT_QUARTER`) and counted from 1 for display (`EMT_ISO_WEEK`, `EMT_ISO_WEEKDAY`,",
        "`EMT_QUARTER_NUMBER`, `EMT_WEEK_OF_QUARTER`). The examples are for 2026-12-10 12:48:57.6 UTC.",
        "Durations are numbers of days (a duration cell, or a difference of two date-times) and are",
        "taken to the nearest millisecond. Reading durations or dates written as text back is offered",
        "by the Google Sheets functions only.",
        "",
    ]
    for name, args, example in LISTING:
        summary = re.sub(r",? e\.g\. [^;()]*?(?= \(|;|$)", "", spec(name)[4])   # the example follows
        label = name + "(" + ", ".join(str(a) for a in args) + ")"
        note = "; here `A2` holds the stamp text" if name == "EMT_PARSE" else ""
        lines += [f"## {label}", "", f"{summary}{note}. Example: {example}.", "", "```", plain(name, *args), "```", ""]
    lines += ["## The same as LET formulas (Excel 365, LibreOffice 24.8 or later)", "",
              "Shorter, with each argument bound once at the start: change the first bindings.", ""]
    for name, args in [("EMT_STAMP", ("A2", 5)), ("EMT_TIME", ("A2", 3)), ("EMT_MJD", ("A2", 5)),
                       ("EMT_WORDS", ("A2", '"quarter"')), ("EMT_NEXT_QUARTERLY", ("A2", 3, 1)), ("EMT_PARSE", ("A2",))]:
        lines += [f"### {name}", "", "```", let_formula(name, *args), "```", ""]
    with open(os.path.join(directory, "formulas.md"), "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines))

    out = [
        "// Earth Metric Time — named LAMBDA functions for Excel 365.",
        f"// {LICENCE}. {PROJECT_URL}",
        "// Generated by gen/emt_formulas.py; do not edit by hand.",
        "//",
        "// Advanced Formula Environment (Excel Labs add-in): paste this whole file into the *Workbook*",
        "// module (Formulas tab), or use 'Import from text'. Names defined in any other module get the",
        "// module name as a prefix (Module1.EMT_STAMP) and the plain names would give #NAME?.",
        "// Name Manager: for each function create a name (the text before '=') and paste the text between",
        "// '=' and the final ';' into 'Refers to', preceded by '='.",
        "//",
        "// serial is a date-time in UTC, in whichever date system (1900 or 1904) the workbook uses.",
        "// Results are #N/A outside 1900-03-01 .. 9999-12-31. An optional argument given as an empty",
        "// cell means the default, as if it were omitted.",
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
