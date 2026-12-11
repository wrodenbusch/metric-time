"""Earth Metric Time reference implementation. Pure integer arithmetic, stdlib only.

This file is the executable form of SPEC.md. Every other implementation must agree
with it on vectors/vectors.json. Instants are integer nanoseconds since the Unix epoch
(POSIX time: every day is exactly 86 400 s).
"""
import re

NS_PER_DAY = 86_400_000_000_000
MJD_UNIX_EPOCH = 40_587  # MJD of 1970-01-01
MAX_FRACTION_DIGITS = 18


# ---------- calendar arithmetic (all divisions are FLOOR divisions) ----------

def days_from_civil(y, m, d):
    """Days since 1970-01-01 of a proleptic Gregorian date."""
    y -= m <= 2
    era = y // 400
    yoe = y - era * 400
    doy = (153 * (m + (-3 if m > 2 else 9)) + 2) // 5 + d - 1
    doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
    return era * 146097 + doe - 719468


def civil_year(unix_day):
    """Proleptic Gregorian year containing a day (days since 1970-01-01)."""
    z = unix_day + 719468
    era = z // 146097
    doe = z - era * 146097
    yoe = (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365
    doy = doe - (365 * yoe + yoe // 4 - yoe // 100)
    mp = (5 * doy + 2) // 153
    m = mp + (3 if mp < 10 else -9)
    return yoe + era * 400 + (m <= 2)


def weekday_of_unix_day(unix_day):
    return (unix_day + 3) % 7  # 0 = Monday; 1970-01-01 was a Thursday


def year_start(week_year):
    """Unix day of day 0 of a week-year: the Monday of the week containing 4 January."""
    jan4 = days_from_civil(week_year, 1, 4)
    return jan4 - weekday_of_unix_day(jan4)


def year_length(week_year):
    return year_start(week_year + 1) - year_start(week_year)  # 364 or 371


def is_long_year(week_year):
    return year_length(week_year) == 371


def from_unix_ns(ns):
    """-> dict of every field of the instant."""
    unix_day, ns_of_day = divmod(ns, NS_PER_DAY)
    wd = weekday_of_unix_day(unix_day)
    week_year = civil_year(unix_day - wd + 3)  # the year of this week's Thursday
    day = unix_day - year_start(week_year)
    return {
        "week_year": week_year, "day": day, "ns_of_day": ns_of_day,
        "weekday": wd, "week": day // 7, "quarter": day // 91,
        "leap_week": day >= 364, "long_year": is_long_year(week_year),
        "mjd_day": unix_day + MJD_UNIX_EPOCH,
    }


def to_unix_ns(week_year, day, ns_of_day=0):
    if not 0 <= day < year_length(week_year):
        raise ValueError("day out of range for year")
    if not 0 <= ns_of_day < NS_PER_DAY:
        raise ValueError("time of day out of range")
    return (year_start(week_year) + day) * NS_PER_DAY + ns_of_day


def plus_years(week_year, day, n, overflow="clamp"):
    """Same day number n years on. A leap-week day landing in a short year clamps to day 363."""
    y = week_year + n
    if day >= year_length(y):
        if overflow != "clamp":
            raise ValueError("no such day in target year")
        day = 363
    return y, day


# ---------- formatting (fractions are TRUNCATED, never rounded) ----------

def frac_digits(ns_of_day, precision):
    return str(ns_of_day * 10**precision // NS_PER_DAY).zfill(precision) if precision else ""


def fmt_year(y):
    return ("-" if y < 0 else "") + str(abs(y)).zfill(4)


def _stamp(ns, precision, sep):
    f = from_unix_ns(ns)
    s = f"{fmt_year(f['week_year'])}{sep}{f['day']:03d}"
    return s + ("." + frac_digits(f["ns_of_day"], precision) if precision else "")


def format_stamp(ns, precision=5):
    """'2026@346.53412'. precision 0 gives the date alone, '2026@346'."""
    return _stamp(ns, precision, "@")


def format_restricted(ns, precision=5):
    """'2026emt346.53412' — the one fallback for identifiers that forbid '@'."""
    return _stamp(ns, precision, "emt")


def format_url(ns, precision=5):
    """'2026%40346.53412' — for use inside a URL path or query."""
    return _stamp(ns, precision, "%40")


def format_short(ns, precision=3):
    """'@346.534' — DISPLAY ONLY (year implied). Never stored, never parsed."""
    f = from_unix_ns(ns)
    return f"@{f['day']:03d}" + ("." + frac_digits(f["ns_of_day"], precision) if precision else "")


def format_time(ns, precision=3):
    """'534emt' or '534.12emt': millidays, then decimals of a milliday. precision >= 3."""
    if precision < 3:
        raise ValueError("a time alone has at least three digits")
    d = frac_digits(ns % NS_PER_DAY, precision)
    return d[:3] + ("." + d[3:] if precision > 3 else "") + "emt"


def format_clock(ns, precision=3):
    """'.534' — clock faces only."""
    if precision < 1:
        raise ValueError("precision must be at least 1")
    return "." + frac_digits(ns % NS_PER_DAY, precision)


def format_mjd(ns, precision=5):
    """'mjd61384.53412'. A real number; truncated toward minus infinity."""
    units = (ns + MJD_UNIX_EPOCH * NS_PER_DAY) * 10**precision // NS_PER_DAY
    sign, units = ("-" if units < 0 else ""), abs(units)
    whole, frac = divmod(units, 10**precision)
    return f"mjd{sign}{whole}" + (f".{str(frac).zfill(precision)}" if precision else "")


# ---------- parsing (strict) ----------

_STAMP = re.compile(r"\A(-?)([0-9]{4,})(@|emt)([0-9]{3})(?:\.([0-9]{1,18}))?\Z")
_MJD = re.compile(r"\A(?:mjd|MJD ?)(-?)([0-9]+)(?:\.([0-9]{1,18}))?\Z")
_TIME = re.compile(r"\A([0-9]{3})(?:\.([0-9]{1,15}))?(?:emt| EMT)\Z")


def _earliest(units, scale):
    """Earliest whole nanosecond inside [units/scale, (units+1)/scale) days; if the interval is
    narrower than a nanosecond and contains none, the floor of its start. This makes
    parse(format(t, p)) == t exactly once p >= 14, and format(parse(s), p) == s for every s
    that format can produce."""
    c = -((-units * NS_PER_DAY) // scale)  # ceiling of the interval start
    return c if c * scale < (units + 1) * NS_PER_DAY else units * NS_PER_DAY // scale


def frac_to_ns(digits):
    return _earliest(int(digits), 10 ** len(digits)) if digits else 0


def parse(s):
    """Stamp ('2026@346.534'), restricted form ('2026emt346.534') or MJD ('mjd61384.534',
    'MJD 61384.534') -> unix ns: the earliest nanosecond inside the named interval (see _earliest). Raises ValueError."""
    m = _STAMP.match(s)
    if m:
        sign, y, _, d, f = m.groups()
        if (len(y) > 4 and y[0] == "0") or (sign and int(y) == 0):
            raise ValueError("non-canonical year")
        return to_unix_ns(-int(y) if sign else int(y), int(d), frac_to_ns(f))
    m = _MJD.match(s)
    if m:
        sign, n, f = m.groups()
        f = f or ""
        if len(n) > 1 and n[0] == "0":
            raise ValueError("non-canonical day count")
        units = int(n + f)
        if sign:
            if units == 0:
                raise ValueError("negative zero")
            units = -units
        return _earliest(units, 10 ** len(f)) - MJD_UNIX_EPOCH * NS_PER_DAY
    raise ValueError(f"not an Earth Metric Time string: {s!r}")


def parse_url(s):
    """Accepts the '%40' spelling (either case of hex is the same here) as well as '@'."""
    return parse(s.replace("%40", "@", 1))


def parse_time(s):
    """'534emt', '534.12emt', '534 EMT' -> ns of day (a time alone is not an instant)."""
    m = _TIME.match(s)
    if not m:
        raise ValueError(f"not an Earth Metric Time time of day: {s!r}")
    return frac_to_ns(m.group(1) + (m.group(2) or ""))


# ---------- durations ----------

# Named units (SPEC §3b), in nanoseconds. Every library exposes these five constants.
DAY = NS_PER_DAY                  # d
DECIDAY = NS_PER_DAY // 10        # dd   8 640 000 000 000 ns = 2 h 24 min
CENTIDAY = NS_PER_DAY // 100      # cd     864 000 000 000 ns = 14 min 24 s
MILLIDAY = NS_PER_DAY // 1000     # md      86 400 000 000 ns = 86.4 s
MICRODAY = NS_PER_DAY // 1000000  # ud          86 400 000 ns = 0.0864 s
UNITS = [("DAY", "d", DAY), ("DECIDAY", "dd", DECIDAY), ("CENTIDAY", "cd", CENTIDAY),
         ("MILLIDAY", "md", MILLIDAY), ("MICRODAY", "ud", MICRODAY)]

_UNITS = {"d": 1, "dd": 10, "cd": 100, "md": 1000, "ud": 1_000_000, "µd": 1_000_000}


def format_duration(ns, unit="d", precision=3):
    """Decimal days ('0.062d'), decidays ('dd'), centidays ('cd'), millidays ('62.500md') or
    microdays ('ud'). Truncated toward zero. The default output (days, 3 digits) is unchanged."""
    scale = _UNITS[unit] * 10**precision
    units = abs(ns) * scale // NS_PER_DAY
    whole, frac = divmod(units, 10**precision)
    sign = "-" if ns < 0 and units else ""
    return f"{sign}{whole}" + (f".{str(frac).zfill(precision)}" if precision else "") + ("ud" if unit == "µd" else unit)


_DUR = re.compile(r"\A(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|dd|cd|md|ud|µd)\Z")


def parse_duration(s):
    """'0.0625d', '2cd', '62.5md', '10ud', '-1.5d' -> signed nanoseconds: the smallest magnitude that formats
    back to the same digits (else truncated toward zero). No whitespace; canonical integer part (no leading zeros except a single 0)."""
    m = _DUR.match(s)
    if not m:
        raise ValueError(f"not an Earth Metric Time duration: {s!r}")
    sign, n, f, unit = m.groups()
    f = f or ""
    if len(n) > 1 and n[0] == "0":
        raise ValueError("non-canonical duration")
    ns = _earliest(int(n + f), _UNITS[unit] * 10 ** len(f))  # same rule as instants, on the magnitude
    return -ns if sign else ns


# Durations in words (SPEC §3b). Formal names, and the everyday short names (plural unchanged).
_DW_FORMAL = {"d": ("day", "days"), "dd": ("deciday", "decidays"), "cd": ("centiday", "centidays"),
              "md": ("milliday", "millidays"), "ud": ("microday", "microdays")}
_DW_SHORT = {"d": ("day", "days"), "dd": ("deci", "deci"), "cd": ("centi", "centi"),
             "md": ("milli", "milli"), "ud": ("micro", "micro")}


def _auto_unit(ns):
    """The largest unit of which the duration holds at least one whole; microdays below that."""
    for _, sym, size in UNITS:
        if abs(ns) >= size:
            return sym
    return "ud"


def duration_words(ns, unit="auto", style="short", precision=0):
    """'2 centi' / '2 centidays'. The number is exactly format_duration's number (truncated toward
    zero, `precision` decimals); the name is singular only when that number is exactly '1' or '-1'.
    unit='auto' picks the largest unit with a whole count of at least 1 (30 minutes -> '2 centi')."""
    if unit == "auto":
        unit = _auto_unit(ns)
    if unit == "µd":
        unit = "ud"
    names = {"short": _DW_SHORT, "formal": _DW_FORMAL}[style][unit]
    num = format_duration(ns, unit, precision)[: -len(unit)]
    return f"{num} {names[0] if num.lstrip('-') == '1' else names[1]}"


_DW_RX = re.compile(r"\A(-?[0-9]+(?:\.[0-9]{1,18})?) ([a-z]+)\Z")
_DW_WORDS = {}
for _sym in _DW_FORMAL:
    for _style in (_DW_FORMAL, _DW_SHORT):
        _DW_WORDS.setdefault(_style[_sym][0], (_sym, "one"))
        _DW_WORDS[_style[_sym][1]] = (_sym, "many") if _style[_sym][1] != _style[_sym][0] else (_sym, "any")


def parse_duration_words(s):
    """Strict inverse of duration_words: '2 centi', '1 deciday', '0.5 days' -> signed ns (same
    earliest-instant rule as parse_duration). Singular name only with the number exactly '1' or '-1'."""
    m = _DW_RX.match(s)
    if not m or m.group(2) not in _DW_WORDS:
        raise ValueError(f"not an Earth Metric Time duration in words: {s!r}")
    num, word = m.groups()
    sym, number = _DW_WORDS[word]
    if number == "one" and num.lstrip("-") != "1":
        raise ValueError("singular unit name needs the number 1")
    if number == "many" and num.lstrip("-") == "1":
        raise ValueError("plural unit name with the number 1")
    return parse_duration(num + sym)


_ONES = "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen".split()
_TENS = "_ _ twenty thirty forty fifty sixty seventy eighty ninety".split()


def spoken(millidays):
    """English spoken form of a three-digit time: 534 -> 'five thirty-four E M T'.
    First digit as a word, then the last two digits as a number: '00' is 'hundred', '0n' is 'oh n'."""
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


# ---------- dates in words (SPEC §3a, English) ----------

WEEKDAYS = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
SEASONS = ["Winter", "Spring", "Summer", "Fall"]


def ordinal(n):
    if 10 <= n % 100 <= 20:
        suf = "th"
    else:
        suf = {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")
    return f"{n}{suf}"


def labels(week_year, day):
    """1-based display labels (SPEC §3a) for a day of a week-year."""
    if not 0 <= day < year_length(week_year):
        raise ValueError("day out of range for year")
    leap = day >= 364
    return {
        "iso_week": day // 7 + 1, "iso_weekday": day % 7 + 1,
        "quarter_number": None if leap else day // 91 + 1,
        "week_of_quarter": None if leap else (day % 91) // 7 + 1,
        "weekday_name": WEEKDAYS[day % 7], "leap_week": leap,
        # draft 7: optional four-week moons (1-13), day of moon 1-28; none in the leap week
        "moon": None if leap else day // 28 + 1,
        "day_of_moon": None if leap else day % 28 + 1,
    }


def words(week_year, day, style="quarter"):
    """English written-out form. style: day | quarter | year | week | season | display | moon."""
    L = labels(week_year, day)
    wd, y = L["weekday_name"], fmt_year(week_year)
    if style == "day":
        return f"{y} day {day:03d}"
    if style == "display":
        return f"{wd} · leap week" if L["leap_week"] else f"{wd} · week {L['iso_week']} · Q{L['quarter_number']}"
    if L["leap_week"] and style in ("quarter", "season", "moon"):
        return f"leap {wd} {y}"
    if style == "quarter":
        return f"the {ordinal(L['week_of_quarter'])} {wd} of Q{L['quarter_number']} {y}"
    if style == "season":
        return f"the {ordinal(L['week_of_quarter'])} {wd} of {SEASONS[L['quarter_number'] - 1]} {y}"
    if style == "year":
        return f"the {ordinal(L['iso_week'])} {wd} of {y}"
    if style == "week":
        return f"{wd} of week {L['iso_week']}, {y}"
    if style == "moon":
        return f"moon {L['moon']}, day {L['day_of_moon']}, {y}"
    raise ValueError("unknown style")


_W_YEAR = r"(-?[0-9]{4,})"
_W_WD = "(" + "|".join(WEEKDAYS) + ")"
_W_ORD = r"([1-9][0-9]?)(st|nd|rd|th)"
_W_PATTERNS = [
    ("day", re.compile(rf"\A{_W_YEAR} day ([0-9]{{3}})\Z")),
    ("quarter", re.compile(rf"\Athe {_W_ORD} {_W_WD} of Q([1-4]) {_W_YEAR}\Z")),
    ("season", re.compile(rf"\Athe {_W_ORD} {_W_WD} of (Winter|Spring|Summer|Fall|Autumn) {_W_YEAR}\Z")),
    ("year", re.compile(rf"\Athe {_W_ORD} {_W_WD} of {_W_YEAR}\Z")),
    ("week", re.compile(rf"\A{_W_WD} of week ([1-9][0-9]?), {_W_YEAR}\Z")),
    ("leap", re.compile(rf"\Aleap {_W_WD} {_W_YEAR}\Z")),
    ("moon", re.compile(rf"\Amoon ([1-9][0-9]?), day ([1-9][0-9]?), {_W_YEAR}\Z")),
]


def _year_of(s):
    if (s.startswith("-") and int(s) == 0) or (len(s.lstrip("-")) > 4 and s.lstrip("-")[0] == "0"):
        raise ValueError("non-canonical year")
    return int(s)


def parse_words(s):
    """Strict inverse of words(): returns (week_year, day). Exact casing and spacing; the ordinal
    suffix must be the correct one for the number."""
    for kind, rx in _W_PATTERNS:
        m = rx.match(s)
        if not m:
            continue
        g = m.groups()
        if kind == "day":
            y, d = _year_of(g[0]), int(g[1])
        elif kind == "leap":
            y = _year_of(g[1]); d = 364 + WEEKDAYS.index(g[0])
        elif kind == "moon":
            mo, dm = int(g[0]), int(g[1])
            if not (1 <= mo <= 13 and 1 <= dm <= 28):
                raise ValueError("a year has 13 moons of 28 days")
            y = _year_of(g[2]); d = (mo - 1) * 28 + dm - 1
        elif kind == "week":
            y = _year_of(g[2]); d = (int(g[1]) - 1) * 7 + WEEKDAYS.index(g[0])
        else:
            n, suf, wd, rest = int(g[0]), g[1], g[2], g[3:]
            if ordinal(n) != f"{n}{suf}":
                raise ValueError("wrong ordinal suffix")
            w = WEEKDAYS.index(wd)
            if kind == "year":
                y = _year_of(rest[0]); d = (n - 1) * 7 + w
            else:
                q = int(rest[0]) - 1 if kind == "quarter" else (["Winter", "Spring", "Summer", "Fall", "Autumn"].index(rest[0]) if rest[0] != "Autumn" else 3)
                y = _year_of(rest[1])
                if n > 13:
                    raise ValueError("a quarter has 13 weeks")
                d = q * 91 + (n - 1) * 7 + w
        if not 0 <= d < year_length(y):
            raise ValueError("no such day in that year")
        return y, d
    raise ValueError(f"not an Earth Metric Time date in words: {s!r}")


# ---------- recurrences ----------

def nth_weekday_of_quarter(week_year, quarter_number, n, iso_weekday):
    """Day number of the nth (1–13, or -1..-13 counting from the end) given weekday (1 = Monday) of a quarter (1–4)."""
    if not 1 <= quarter_number <= 4 or not 1 <= iso_weekday <= 7 or n == 0 or not -13 <= n <= 13:
        raise ValueError("out of range")
    week = n - 1 if n > 0 else 13 + n
    return (quarter_number - 1) * 91 + week * 7 + iso_weekday - 1


def nth_weekday_of_year(week_year, n, iso_weekday):
    """Day number of the nth (1..52/53, or negative from the end) given weekday of a week-year."""
    weeks = year_length(week_year) // 7
    if not 1 <= iso_weekday <= 7 or n == 0 or not -weeks <= n <= weeks:
        raise ValueError("out of range")
    week = n - 1 if n > 0 else weeks + n
    return week * 7 + iso_weekday - 1


def next_quarterly(after_ns, n, iso_weekday):
    """Start (00:00 UTC) of the next nth-weekday-of-the-quarter strictly after an instant -> unix ns."""
    f = from_unix_ns(after_ns)
    y = f["week_year"]
    for yy in (y, y + 1):
        for q in (1, 2, 3, 4):
            t = to_unix_ns(yy, nth_weekday_of_quarter(yy, q, n, iso_weekday))
            if t > after_ns:
                return t
    raise AssertionError("unreachable")
