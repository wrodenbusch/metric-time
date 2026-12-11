"""Integer core of Earth Metric Time: a typed port of ``reference/emt_ref.py``.

Everything here works on plain ``int`` nanoseconds since the Unix epoch (POSIX time:
every day is exactly 86 400 s).  No floats, no imports beyond ``re`` and ``typing``.
All divisions are floor divisions; all fractions are truncated, never rounded.
"""
from __future__ import annotations

import re
from typing import Dict, NamedTuple, Optional, Tuple

NS_PER_DAY = 86_400_000_000_000
NS_PER_DECIDAY = 8_640_000_000_000  # dd: 2 h 24 min
NS_PER_CENTIDAY = 864_000_000_000  # cd: 14 min 24 s
NS_PER_MILLIDAY = 86_400_000_000  # md: 86.4 s
NS_PER_MICRODAY = 86_400_000  # ud: 0.0864 s

#: The named units of SPEC section 3b: (constant name, symbol, nanoseconds), largest first.
UNITS: Tuple[Tuple[str, str, int], ...] = (
    ("DAY", "d", NS_PER_DAY), ("DECIDAY", "dd", NS_PER_DECIDAY), ("CENTIDAY", "cd", NS_PER_CENTIDAY),
    ("MILLIDAY", "md", NS_PER_MILLIDAY), ("MICRODAY", "ud", NS_PER_MICRODAY),
)
MJD_UNIX_EPOCH = 40_587  # MJD of 1970-01-01
MAX_FRACTION_DIGITS = 18

WEEKDAY_NAMES = ("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday")


class ParseError(ValueError):
    """A string is not a valid Earth Metric Time form (parsing is strict)."""


class Fields(NamedTuple):
    """Every field of an instant (SPEC section 5.1). Days, weeks, weekdays and quarters count from 0."""

    week_year: int  #: ISO 8601 week-numbering year. NOT the Gregorian year.
    day: int  #: 0-363, or 0-370 in a long year
    ns_of_day: int  #: 0 <= ns_of_day < 86.4e12
    weekday: int  #: 0 = Monday ... 6 = Sunday
    week: int  #: day // 7
    quarter: int  #: day // 91; the value 4 means the leap week
    leap_week: bool  #: day >= 364
    long_year: bool  #: the week-year has 371 days
    mjd_day: int  #: Modified Julian Day number


# ---------- calendar arithmetic (all divisions are FLOOR divisions) ----------

def days_from_civil(y: int, m: int, d: int) -> int:
    """Days since 1970-01-01 of a proleptic Gregorian date."""
    y -= m <= 2
    era = y // 400
    yoe = y - era * 400
    doy = (153 * (m + (-3 if m > 2 else 9)) + 2) // 5 + d - 1
    doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
    return era * 146097 + doe - 719468


def civil_from_days(unix_day: int) -> Tuple[int, int, int]:
    """Proleptic Gregorian (y, m, d) of a day counted from 1970-01-01."""
    z = unix_day + 719468
    era = z // 146097
    doe = z - era * 146097
    yoe = (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365
    doy = doe - (365 * yoe + yoe // 4 - yoe // 100)
    mp = (5 * doy + 2) // 153
    d = doy - (153 * mp + 2) // 5 + 1
    m = mp + (3 if mp < 10 else -9)
    return yoe + era * 400 + (m <= 2), m, d


def civil_year(unix_day: int) -> int:
    """Proleptic Gregorian year containing a day (days since 1970-01-01)."""
    return civil_from_days(unix_day)[0]


def weekday_of_unix_day(unix_day: int) -> int:
    """0 = Monday ... 6 = Sunday; 1970-01-01 was a Thursday."""
    return (unix_day + 3) % 7


def year_start(week_year: int) -> int:
    """Unix day of day 0 of a week-year: the Monday of the week containing 4 January."""
    jan4 = days_from_civil(week_year, 1, 4)
    return jan4 - weekday_of_unix_day(jan4)


def year_length(week_year: int) -> int:
    """364 or 371."""
    return year_start(week_year + 1) - year_start(week_year)


def is_long_year(week_year: int) -> bool:
    return year_length(week_year) == 371


def from_unix_ns(ns: int) -> Fields:
    """Every field of the instant ``ns`` (integer nanoseconds since the Unix epoch)."""
    unix_day, ns_of_day = divmod(ns, NS_PER_DAY)
    wd = (unix_day + 3) % 7
    week_year = civil_year(unix_day - wd + 3)  # the year of this week's Thursday
    start = year_start(week_year)
    day = unix_day - start
    return Fields(
        week_year, day, ns_of_day, wd, day // 7, day // 91, day >= 364,
        year_start(week_year + 1) - start == 371, unix_day + MJD_UNIX_EPOCH,
    )


def to_unix_ns(week_year: int, day: int, ns_of_day: int = 0) -> int:
    """Fields -> integer nanoseconds since the Unix epoch. The day must exist in that year."""
    if not 0 <= day < year_length(week_year):
        raise ValueError(f"day {day} out of range for week-year {week_year}")
    if not 0 <= ns_of_day < NS_PER_DAY:
        raise ValueError("time of day out of range")
    return (year_start(week_year) + day) * NS_PER_DAY + ns_of_day


def plus_years(week_year: int, day: int, n: int, overflow: str = "clamp") -> Tuple[int, int]:
    """Same day number ``n`` years on. A leap-week day (364-370) landing in a short year
    clamps to day 363, or raises ``ValueError`` with ``overflow="raise"``."""
    if overflow not in ("clamp", "raise"):
        raise ValueError("overflow must be 'clamp' or 'raise'")
    y = week_year + n
    if day >= year_length(y):
        if overflow != "clamp":
            raise ValueError(f"day {day} does not exist in week-year {y}")
        day = 363
    return y, day


# ---------- formatting (fractions are TRUNCATED, never rounded) ----------

def _precision(precision: int, lowest: int = 0) -> int:
    if isinstance(precision, bool) or not isinstance(precision, int):
        raise TypeError("precision must be an int")
    if not lowest <= precision <= MAX_FRACTION_DIGITS:
        raise ValueError(f"precision must be between {lowest} and {MAX_FRACTION_DIGITS}")
    return precision


def frac_digits(ns_of_day: int, precision: int) -> str:
    """The first ``precision`` decimals of the day fraction, truncated."""
    return str(ns_of_day * 10**precision // NS_PER_DAY).zfill(precision) if precision else ""


def fmt_year(y: int) -> str:
    return ("-" if y < 0 else "") + str(abs(y)).zfill(4)


def _stamp(ns: int, precision: int, sep: str) -> str:
    _precision(precision)
    f = from_unix_ns(ns)
    s = f"{fmt_year(f.week_year)}{sep}{f.day:03d}"
    return s + ("." + frac_digits(f.ns_of_day, precision) if precision else "")


def format_stamp(ns: int, precision: int = 5) -> str:
    """``'2026@346.53412'``. Precision 0 gives the date alone, ``'2026@346'``."""
    return _stamp(ns, precision, "@")


def format_date(ns: int) -> str:
    """``'2026@346'``: a whole day."""
    return _stamp(ns, 0, "@")


def format_restricted(ns: int, precision: int = 5) -> str:
    """``'2026emt346.53412'``: the one fallback for identifiers that forbid ``@``."""
    return _stamp(ns, precision, "emt")


def format_url(ns: int, precision: int = 5) -> str:
    """``'2026%40346.53412'``: for use inside a URL path or query."""
    return _stamp(ns, precision, "%40")


def format_short(ns: int, precision: int = 3) -> str:
    """``'@346.534'``: DISPLAY ONLY (year implied). Never stored, never parsed."""
    _precision(precision)
    f = from_unix_ns(ns)
    return f"@{f.day:03d}" + ("." + frac_digits(f.ns_of_day, precision) if precision else "")


def format_time(ns: int, precision: int = 3) -> str:
    """``'534emt'`` or ``'534.12emt'``: millidays, then decimals of a milliday. precision >= 3."""
    if isinstance(precision, int) and not isinstance(precision, bool) and precision < 3:
        raise ValueError("a time alone has at least three digits")
    _precision(precision, 3)
    d = frac_digits(ns % NS_PER_DAY, precision)
    return d[:3] + ("." + d[3:] if precision > 3 else "") + "emt"


def format_clock(ns: int, precision: int = 3) -> str:
    """``'.534'``: clock faces only. Never stored or exchanged."""
    _precision(precision, 1)
    return "." + frac_digits(ns % NS_PER_DAY, precision)


def format_mjd(ns: int, precision: int = 5) -> str:
    """``'mjd61384.53412'``: the Modified Julian Date, truncated toward minus infinity."""
    _precision(precision)
    units = (ns + MJD_UNIX_EPOCH * NS_PER_DAY) * 10**precision // NS_PER_DAY
    sign, units = ("-" if units < 0 else ""), abs(units)
    whole, frac = divmod(units, 10**precision)
    return f"mjd{sign}{whole}" + (f".{str(frac).zfill(precision)}" if precision else "")


# ---------- parsing (strict) ----------

_STAMP = re.compile(r"\A(-?)([0-9]{4,})(@|emt)([0-9]{3})(?:\.([0-9]{1,18}))?\Z")
_MJD = re.compile(r"\A(?:mjd|MJD ?)(-?)([0-9]+)(?:\.([0-9]{1,18}))?\Z")
_TIME = re.compile(r"\A([0-9]{3})(?:\.([0-9]{1,15}))?(?:emt| EMT)\Z")
_STAMP_SHAPE = re.compile(r"\A-?[0-9]{4,}@[0-9]{3}(?:\.[0-9]{1,18})?\Z")


def _earliest(units: int, scale: int, per_day: int = NS_PER_DAY) -> int:
    """Earliest whole tick inside [units/scale, (units+1)/scale) days, where a day has ``per_day``
    ticks (nanoseconds by default); if the interval is narrower than a tick and contains none,
    the floor of its start. This makes parse(format(t, p)) == t exactly once p >= 14, and
    format(parse(s), p) == s for every s that format can produce."""
    c = -((-units * per_day) // scale)  # ceiling of the interval start
    return int(c) if c * scale < (units + 1) * per_day else int(units * per_day // scale)


def frac_to_ns(digits: Optional[str], per_day: int = NS_PER_DAY) -> int:
    return _earliest(int(digits), 10 ** len(digits), per_day) if digits else 0


def parse(s: str) -> int:
    """Stamp (``'2026@346.534'``), restricted form (``'2026emt346.534'``) or day count
    (``'mjd61384.534'``, ``'MJD 61384.534'``) -> Unix ns: the earliest nanosecond inside the
    interval the text names (its start, for up to 11 fraction digits).

    Strict: the whole string must match. Raises :class:`ParseError` (a ``ValueError``)."""
    return parse_ticks(s, NS_PER_DAY)


def parse_ticks(s: str, per_day: int) -> int:
    """:func:`parse` at another resolution: the result counts ticks since the Unix epoch, with
    ``per_day`` ticks in a day (``86_400_000_000`` for microseconds). The rule is the same at
    every resolution: the earliest representable instant inside the named interval."""
    if not isinstance(s, str):
        raise TypeError("parse() needs a str")
    m = _STAMP.match(s)
    if m:
        sign, y, _, d, f = m.groups()
        if (len(y) > 4 and y[0] == "0") or (sign and int(y) == 0):
            raise ParseError(f"non-canonical year: {s!r}")
        week_year, day = (-int(y) if sign else int(y)), int(d)
        if day >= year_length(week_year):
            raise ParseError(f"day {day} out of range for week-year {week_year}: {s!r}")
        return (year_start(week_year) + day) * per_day + frac_to_ns(f, per_day)
    m = _MJD.match(s)
    if m:
        sign, n, f = m.groups()
        f = f or ""
        if len(n) > 1 and n[0] == "0":
            raise ParseError(f"non-canonical day count: {s!r}")
        units = int(n + f)
        if sign:
            if units == 0:
                raise ParseError(f"negative zero: {s!r}")
            units = -units
        return _earliest(units, 10 ** len(f), per_day) - MJD_UNIX_EPOCH * per_day
    raise ParseError(f"not an Earth Metric Time string: {s!r}")


def parse_url(s: str) -> int:
    """Like :func:`parse`, but also accepts the ``%40`` spelling of ``@``."""
    if not isinstance(s, str):
        raise TypeError("parse_url() needs a str")
    return parse(s.replace("%40", "@", 1))


def parse_time(s: str) -> int:
    """``'534emt'``, ``'534.12emt'``, ``'534 EMT'`` -> ns of day (a time alone is not an instant)."""
    if not isinstance(s, str):
        raise TypeError("parse_time() needs a str")
    m = _TIME.match(s)
    if not m:
        raise ParseError(f"not an Earth Metric Time time of day: {s!r}")
    return frac_to_ns(m.group(1) + (m.group(2) or ""))


def is_stamp(s: object) -> bool:
    """True if ``s`` is a valid EMT stamp such as ``'2026@346.534'``.

    Use it as a guard *before* e-mail, ``user@host`` or @-mention detection (SPEC section 4):
    a stamp has the shape of an e-mail address and naive validators accept it."""
    if not isinstance(s, str) or not _STAMP_SHAPE.match(s):
        return False
    try:
        parse(s)
    except ValueError:
        return False
    return True


# ---------- durations ----------

_UNITS = {"d": 1, "dd": 10, "cd": 100, "md": 1000, "ud": 1_000_000, "µd": 1_000_000}


def format_duration(ns: int, unit: str = "d", precision: int = 3) -> str:
    """Decimal days (``'0.062d'``), decidays (``'dd'``), centidays (``'cd'``), millidays
    (``'62.500md'``) or microdays (``'ud'``). Truncated toward zero. The default is days, 3 digits."""
    _precision(precision)
    if unit not in _UNITS:
        raise ValueError("unit must be 'd', 'dd', 'cd', 'md' or 'ud'")
    scale = _UNITS[unit] * 10**precision
    units = abs(ns) * scale // NS_PER_DAY
    whole, frac = divmod(units, 10**precision)
    sign = "-" if ns < 0 and units else ""
    return (f"{sign}{whole}" + (f".{str(frac).zfill(precision)}" if precision else "")
            + ("ud" if unit == "µd" else unit))


_DUR = re.compile(r"\A(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|dd|cd|md|ud|µd)\Z")


def parse_duration(s: str) -> int:
    """``'0.0625d'``, ``'2cd'``, ``'1dd'``, ``'62.5md'``, ``'10ud'``, ``'-1.5d'`` -> signed nanoseconds: the smallest
    magnitude inside the written interval (the same rule as for instants), so
    ``format(parse(s)) == s`` and 14 digits of a day carry a nanosecond exactly.
    Strict: no whitespace, no leading zeros beyond a single 0."""
    if not isinstance(s, str):
        raise TypeError("parse_duration() needs a str")
    m = _DUR.match(s)
    if not m:
        raise ParseError(f"not an Earth Metric Time duration: {s!r}")
    sign, n, f, unit = m.groups()
    f = f or ""
    if len(n) > 1 and n[0] == "0":
        raise ParseError(f"non-canonical duration: {s!r}")
    ns = _earliest(int(n + f), _UNITS[unit] * 10 ** len(f))  # same rule as instants, on the magnitude
    return -ns if sign else ns


# Durations in words (SPEC section 3b): formal names, and the everyday short names (no plural).
_DW_FORMAL = {"d": ("day", "days"), "dd": ("deciday", "decidays"), "cd": ("centiday", "centidays"),
              "md": ("milliday", "millidays"), "ud": ("microday", "microdays")}
_DW_SHORT = {"d": ("day", "days"), "dd": ("deci", "deci"), "cd": ("centi", "centi"),
             "md": ("milli", "milli"), "ud": ("micro", "micro")}
_DW_STYLES = {"short": _DW_SHORT, "formal": _DW_FORMAL}
_DW_RX = re.compile(r"\A(-?[0-9]+(?:\.[0-9]{1,18})?) ([a-z]+)\Z")
_DW_WORDS: Dict[str, Tuple[str, str]] = {}  # name -> (symbol, "one" | "many" | "any")
for _sym in _DW_FORMAL:
    for _names in (_DW_FORMAL, _DW_SHORT):
        _one, _many = _names[_sym]
        _DW_WORDS.setdefault(_one, (_sym, "one"))
        _DW_WORDS[_many] = (_sym, "any") if _one == _many else (_sym, "many")


def auto_unit(ns: int) -> str:
    """The symbol of the largest unit of which ``ns`` holds at least one whole (``'d'``, ``'dd'``,
    ``'cd'``, ``'md'``), else ``'ud'``."""
    for _, sym, size in UNITS:
        if abs(ns) >= size:
            return sym
    return "ud"


def duration_words(ns: int, unit: str = "auto", style: str = "short", precision: int = 0) -> str:
    """A duration in English words: ``'2 centi'`` (style ``short``, the everyday form) or
    ``'2 centidays'`` (``formal``). The number is exactly :func:`format_duration`'s (truncated
    toward zero, ``precision`` decimals); the name is singular only when that number is exactly
    ``1`` or ``-1``. ``unit="auto"`` picks the largest unit holding one whole: 30 minutes is
    ``'2 centi'``."""
    _int_arg(ns, "ns")
    if style not in _DW_STYLES:
        raise ValueError("style must be 'short' or 'formal'")
    if unit == "auto":
        unit = auto_unit(ns)
    if unit == "µd":
        unit = "ud"
    if unit not in _DW_FORMAL:
        raise ValueError("unit must be 'auto', 'd', 'dd', 'cd', 'md' or 'ud'")
    one, many = _DW_STYLES[style][unit]
    num = format_duration(ns, unit, precision)[: -len(unit)]
    return f"{num} {one if num.lstrip('-') == '1' else many}"


def parse_duration_words(s: str) -> int:
    """Strict inverse of :func:`duration_words`: ``'2 centi'``, ``'1 deciday'``, ``'0.5 days'``
    -> signed nanoseconds (the same earliest-instant rule as :func:`parse_duration`). Lower case,
    one space; a singular name only with exactly ``1`` / ``-1``, a plural never with them."""
    if not isinstance(s, str):
        raise TypeError("parse_duration_words() needs a str")
    m = _DW_RX.match(s)
    if not m or m.group(2) not in _DW_WORDS:
        raise ParseError(f"not an Earth Metric Time duration in words: {s!r}")
    num, word = m.groups()
    sym, number = _DW_WORDS[word]
    if number == "one" and num.lstrip("-") != "1":
        raise ParseError(f"singular unit name needs the number 1: {s!r}")
    if number == "many" and num.lstrip("-") == "1":
        raise ParseError(f"plural unit name with the number 1: {s!r}")
    return parse_duration(num + sym)


_ONES = ("zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen "
         "fifteen sixteen seventeen eighteen nineteen").split()
_TENS = "_ _ twenty thirty forty fifty sixty seventy eighty ninety".split()


def spoken(millidays: int) -> str:
    """English spoken form of a three-digit time: ``534`` -> ``'five thirty-four E M T'``.

    First digit as a word, then the last two digits as a number: ``00`` is "hundred",
    ``0n`` is "oh n", a leading 0 is "zero". The suffix is always said."""
    if isinstance(millidays, bool) or not isinstance(millidays, int):
        raise TypeError("millidays must be an int")
    if not 0 <= millidays <= 999:
        raise ValueError("millidays out of range")
    h, r = divmod(millidays, 100)
    if r == 0:
        tail = "hundred"
    elif r < 10:
        tail = "oh " + _ONES[r]
    elif r < 20:
        tail = _ONES[r]
    else:
        tail = _TENS[r // 10] + ("-" + _ONES[r % 10] if r % 10 else "")
    return f"{_ONES[h]} {tail} E M T"


# ---------- weeks, quarters and dates in words (SPEC section 3a, English) ----------

SEASON_NAMES = ("Winter", "Spring", "Summer", "Fall")
WORD_STYLES = ("day", "quarter", "season", "year", "week", "moon", "display")


class Labels(NamedTuple):
    """1-based display labels of a day (SPEC section 3a). Weeks, weekdays and quarters are
    labels and count from 1; the 0-based fields of :class:`Fields` are for arithmetic."""

    iso_week: int  #: 1-53, the ISO 8601 week number
    iso_weekday: int  #: 1 = Monday ... 7 = Sunday
    quarter_number: Optional[int]  #: 1-4; None in the leap week
    week_of_quarter: Optional[int]  #: 1-13; None in the leap week
    weekday_name: str  #: "Monday" ... "Sunday"
    leap_week: bool  #: day >= 364
    moon: Optional[int]  #: 1-13, four-week moons (draft 7); None in the leap week
    day_of_moon: Optional[int]  #: 1-28; None in the leap week


def _int_arg(value: object, what: str) -> int:
    if isinstance(value, bool) or not isinstance(value, int):
        raise TypeError(f"{what} must be an int")
    return value


def ordinal(n: int) -> str:
    """``1`` -> ``'1st'``, ``2`` -> ``'2nd'``, ``11`` -> ``'11th'``, ``23`` -> ``'23rd'``."""
    _int_arg(n, "n")
    if 10 <= n % 100 <= 20:
        suf = "th"
    else:
        suf = {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")
    return f"{n}{suf}"


def labels(week_year: int, day: int) -> Labels:
    """The 1-based display labels of a day of a week-year."""
    _int_arg(week_year, "week_year")
    _int_arg(day, "day")
    if not 0 <= day < year_length(week_year):
        raise ValueError(f"day {day} out of range for week-year {week_year}")
    leap = day >= 364
    return Labels(
        day // 7 + 1, day % 7 + 1,
        None if leap else day // 91 + 1,
        None if leap else (day % 91) // 7 + 1,
        WEEKDAY_NAMES[day % 7], leap,
        None if leap else day // 28 + 1,
        None if leap else day % 28 + 1,
    )


def words(week_year: int, day: int, style: str = "quarter") -> str:
    """A day written out in English (SPEC section 3a), for 2026 day 346:

    ``day`` "2026 day 346" · ``quarter`` "the 11th Thursday of Q4 2026" ·
    ``season`` "the 11th Thursday of Fall 2026" · ``year`` "the 50th Thursday of 2026" ·
    ``week`` "Thursday of week 50, 2026" · ``moon`` "moon 13, day 11, 2026" ·
    ``display`` "Thursday · week 50 · Q4".
    A leap-week day in the ``quarter``, ``season`` and ``moon`` styles is "leap Thursday 2026"."""
    if style not in WORD_STYLES:
        raise ValueError(f"style must be one of {', '.join(WORD_STYLES)}")
    lab = labels(week_year, day)
    wd, y = lab.weekday_name, fmt_year(week_year)
    if style == "day":
        return f"{y} day {day:03d}"
    if style == "display":
        return f"{wd} · leap week" if lab.leap_week else f"{wd} · week {lab.iso_week} · Q{lab.quarter_number}"
    if lab.leap_week and style in ("quarter", "season", "moon"):
        return f"leap {wd} {y}"
    if style == "quarter":
        return f"the {ordinal(lab.week_of_quarter or 0)} {wd} of Q{lab.quarter_number} {y}"
    if style == "season":
        return f"the {ordinal(lab.week_of_quarter or 0)} {wd} of {SEASON_NAMES[(lab.quarter_number or 1) - 1]} {y}"
    if style == "year":
        return f"the {ordinal(lab.iso_week)} {wd} of {y}"
    if style == "moon":
        return f"moon {lab.moon}, day {lab.day_of_moon}, {y}"
    return f"{wd} of week {lab.iso_week}, {y}"


_W_YEAR = r"(-?[0-9]{4,})"
_W_WD = "(" + "|".join(WEEKDAY_NAMES) + ")"
_W_ORD = r"([1-9][0-9]?)(st|nd|rd|th)"
_W_PATTERNS = (
    ("day", re.compile(rf"\A{_W_YEAR} day ([0-9]{{3}})\Z")),
    ("quarter", re.compile(rf"\Athe {_W_ORD} {_W_WD} of Q([1-4]) {_W_YEAR}\Z")),
    ("season", re.compile(rf"\Athe {_W_ORD} {_W_WD} of (Winter|Spring|Summer|Fall|Autumn) {_W_YEAR}\Z")),
    ("year", re.compile(rf"\Athe {_W_ORD} {_W_WD} of {_W_YEAR}\Z")),
    ("week", re.compile(rf"\A{_W_WD} of week ([1-9][0-9]?), {_W_YEAR}\Z")),
    ("leap", re.compile(rf"\Aleap {_W_WD} {_W_YEAR}\Z")),
    ("moon", re.compile(rf"\Amoon ([1-9][0-9]?), day ([1-9][0-9]?), {_W_YEAR}\Z")),
)
_SEASON_INDEX = {"Winter": 0, "Spring": 1, "Summer": 2, "Fall": 3, "Autumn": 3}


def _word_year(s: str, text: str) -> int:
    digits = s.lstrip("-")
    if (s.startswith("-") and int(digits) == 0) or (len(digits) > 4 and digits[0] == "0"):
        raise ParseError(f"non-canonical year: {text!r}")
    return int(s)


def parse_words(s: str) -> Tuple[int, int]:
    """Strict inverse of :func:`words` (except ``display``, which has no year): returns
    ``(week_year, day)``. Exact casing and spacing; the ordinal suffix must be the right one
    for the number; "Autumn" is accepted as well as "Fall". Raises :class:`ParseError`."""
    if not isinstance(s, str):
        raise TypeError("parse_words() needs a str")
    for kind, rx in _W_PATTERNS:
        m = rx.match(s)
        if not m:
            continue
        g = m.groups()
        if kind == "day":
            y, d = _word_year(g[0], s), int(g[1])
        elif kind == "leap":
            y, d = _word_year(g[1], s), 364 + WEEKDAY_NAMES.index(g[0])
        elif kind == "moon":
            mo, dm = int(g[0]), int(g[1])
            if not (1 <= mo <= 13 and 1 <= dm <= 28):
                raise ParseError(f"a year has 13 moons of 28 days: {s!r}")
            y, d = _word_year(g[2], s), (mo - 1) * 28 + dm - 1
        elif kind == "week":
            y, d = _word_year(g[2], s), (int(g[1]) - 1) * 7 + WEEKDAY_NAMES.index(g[0])
        else:
            n, suf, wd, rest = int(g[0]), g[1], g[2], g[3:]
            if ordinal(n) != f"{n}{suf}":
                raise ParseError(f"wrong ordinal suffix: {s!r}")
            w = WEEKDAY_NAMES.index(wd)
            if kind == "year":
                y, d = _word_year(rest[0], s), (n - 1) * 7 + w
            else:
                q = int(rest[0]) - 1 if kind == "quarter" else _SEASON_INDEX[rest[0]]
                y = _word_year(rest[1], s)
                if n > 13:
                    raise ParseError(f"a quarter has 13 weeks: {s!r}")
                d = q * 91 + (n - 1) * 7 + w
        if not 0 <= d < year_length(y):
            raise ParseError(f"no such day in week-year {y}: {s!r}")
        return y, d
    raise ParseError(f"not an Earth Metric Time date in words: {s!r}")


# ---------- recurrences ----------

def nth_weekday_of_quarter(week_year: int, quarter_number: int, n: int, iso_weekday: int) -> int:
    """Day number of the ``n``-th (1-13, or -1..-13 counting from the end) given weekday
    (``iso_weekday`` 1 = Monday) of a quarter (1-4). The answer is the same every year:
    the third Monday of Q2 is always day 105."""
    for value, what in ((week_year, "week_year"), (quarter_number, "quarter_number"),
                        (n, "n"), (iso_weekday, "iso_weekday")):
        _int_arg(value, what)
    if not 1 <= quarter_number <= 4:
        raise ValueError("quarter_number must be 1-4")
    if not 1 <= iso_weekday <= 7:
        raise ValueError("iso_weekday must be 1 (Monday) to 7 (Sunday)")
    if n == 0 or not -13 <= n <= 13:
        raise ValueError("n must be 1-13 or -1..-13")
    week = n - 1 if n > 0 else 13 + n
    return (quarter_number - 1) * 91 + week * 7 + iso_weekday - 1


def nth_weekday_of_year(week_year: int, n: int, iso_weekday: int) -> int:
    """Day number of the ``n``-th (1-52, or 53 in a long year; negative counts from the end)
    given weekday of a week-year. ``n`` equals the ISO week number."""
    for value, what in ((week_year, "week_year"), (n, "n"), (iso_weekday, "iso_weekday")):
        _int_arg(value, what)
    weeks = year_length(week_year) // 7
    if not 1 <= iso_weekday <= 7:
        raise ValueError("iso_weekday must be 1 (Monday) to 7 (Sunday)")
    if n == 0 or not -weeks <= n <= weeks:
        raise ValueError(f"n must be 1-{weeks} or -1..-{weeks} in week-year {week_year}")
    week = n - 1 if n > 0 else weeks + n
    return week * 7 + iso_weekday - 1


def next_quarterly(after_ns: int, n: int, iso_weekday: int) -> int:
    """Start (00:00 UTC, Unix ns) of the next ``n``-th-weekday-of-the-quarter strictly after
    the instant ``after_ns``."""
    _int_arg(after_ns, "after_ns")
    y = from_unix_ns(after_ns).week_year
    for yy in (y, y + 1):
        for q in (1, 2, 3, 4):
            t = to_unix_ns(yy, nth_weekday_of_quarter(yy, q, n, iso_weekday))
            if t > after_ns:
                return t
    raise AssertionError("unreachable")  # pragma: no cover


# ---------- ISO 8601 UTC text (exact to the nanosecond, any year) ----------

_ISO = re.compile(
    r"\A([+-]?)([0-9]{4,})-([0-9]{2})-([0-9]{2})"
    r"(?:[Tt ]([0-9]{2}):([0-9]{2})(?::([0-9]{2})(?:[.,]([0-9]{1,9}))?)?"
    r"(Z|z|[+-][0-9]{2}(?::?[0-9]{2})?)?)?\Z"
)


def parse_iso(s: str) -> int:
    """ISO 8601 / RFC 3339 date or date-time -> Unix ns, exactly (up to 9 fraction digits).

    A missing offset means UTC; a date alone means 00:00 UTC. Leap seconds (``:60``) are not
    representable in EMT and are rejected."""
    m = _ISO.match(s) if isinstance(s, str) else None
    if not m:
        raise ValueError(f"not an ISO 8601 date-time: {s!r}")
    sign, ys, mo, dd, hh, mi, ss, frac, off = m.groups()
    y, mon, d = (-int(ys) if sign == "-" else int(ys)), int(mo), int(dd)
    if sign == "-" and y == 0:
        raise ValueError(f"not an ISO 8601 date-time: {s!r}")
    days = days_from_civil(y, mon, d) if 1 <= mon <= 12 else 0
    if not 1 <= mon <= 12 or civil_from_days(days) != (y, mon, d):
        raise ValueError(f"no such calendar date: {s!r}")
    h, minute, sec = int(hh or 0), int(mi or 0), int(ss or 0)
    if h > 23 or minute > 59 or sec > 59:
        raise ValueError(f"time of day out of range (leap seconds are not representable): {s!r}")
    ns = ((days * 24 + h) * 60 + minute) * 60 + sec
    ns = ns * 1_000_000_000 + (int(frac.ljust(9, "0")) if frac else 0)
    if off and off not in "Zz":
        digits = off[1:].replace(":", "")
        oh, om = int(digits[:2]), int(digits[2:] or 0)
        if oh > 23 or om > 59:
            raise ValueError(f"offset out of range: {s!r}")
        offset_ns = (oh * 60 + om) * 60_000_000_000
        ns -= offset_ns if off[0] == "+" else -offset_ns
    return ns


def format_iso(ns: int, precision: int = 9) -> str:
    """Unix ns -> ``'2026-12-10T12:48:57.600000000Z'`` (proleptic Gregorian, UTC, truncated).

    ``precision`` is the number of fraction-of-second digits, 0-9. Years beyond 9999 are
    written with a leading ``+``."""
    if isinstance(precision, bool) or not isinstance(precision, int):
        raise TypeError("precision must be an int")
    if not 0 <= precision <= 9:
        raise ValueError("precision must be between 0 and 9")
    unix_day, rem = divmod(ns, NS_PER_DAY)
    y, m, d = civil_from_days(unix_day)
    secs, sub = divmod(rem, 1_000_000_000)
    ys = ("-" if y < 0 else "+" if y > 9999 else "") + str(abs(y)).zfill(4)
    out = f"{ys}-{m:02d}-{d:02d}T{secs // 3600:02d}:{secs // 60 % 60:02d}:{secs % 60:02d}"
    if precision:
        out += "." + str(sub).zfill(9)[:precision]
    return out + "Z"
