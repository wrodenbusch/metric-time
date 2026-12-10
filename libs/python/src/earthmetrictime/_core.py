"""Integer core of Earth Metric Time: a typed port of ``reference/emt_ref.py``.

Everything here works on plain ``int`` nanoseconds since the Unix epoch (POSIX time:
every day is exactly 86 400 s).  No floats, no imports beyond ``re`` and ``typing``.
All divisions are floor divisions; all fractions are truncated, never rounded.
"""
from __future__ import annotations

import re
from typing import NamedTuple, Optional, Tuple

NS_PER_DAY = 86_400_000_000_000
NS_PER_MILLIDAY = 86_400_000_000
NS_PER_MICRODAY = 86_400_000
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

_UNITS = {"d": 1, "md": 1000, "ud": 1_000_000, "µd": 1_000_000}


def format_duration(ns: int, unit: str = "d", precision: int = 3) -> str:
    """Decimal days (``'0.062d'``), millidays (``'62.500md'``) or microdays (``'ud'``).
    Truncated toward zero."""
    _precision(precision)
    if unit not in _UNITS:
        raise ValueError("unit must be 'd', 'md' or 'ud'")
    scale = _UNITS[unit] * 10**precision
    units = abs(ns) * scale // NS_PER_DAY
    whole, frac = divmod(units, 10**precision)
    sign = "-" if ns < 0 and units else ""
    return (f"{sign}{whole}" + (f".{str(frac).zfill(precision)}" if precision else "")
            + ("ud" if unit == "µd" else unit))


_DUR = re.compile(r"\A(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|md|ud|µd)\Z")


def parse_duration(s: str) -> int:
    """``'0.0625d'``, ``'62.5md'``, ``'10ud'``, ``'-1.5d'`` -> signed nanoseconds: the smallest
    magnitude inside the written interval (the same rule as for instants), so
    ``format(parse(s)) == s`` and 14 digits of a day carry a nanosecond exactly.
    Strict: no whitespace, no leading zeros beyond a single 0."""
    m = _DUR.match(s) if isinstance(s, str) else None
    if not m:
        raise ParseError(f"not an Earth Metric Time duration: {s!r}")
    sign, n, f, unit = m.groups()
    f = f or ""
    if len(n) > 1 and n[0] == "0":
        raise ParseError(f"non-canonical duration: {s!r}")
    ns = _earliest(int(n + f), _UNITS[unit] * 10 ** len(f))  # same rule as instants, on the magnitude
    return -ns if sign else ns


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
