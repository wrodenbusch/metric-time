"""The :class:`EMT` instant and :class:`Duration` value types, and the stdlib adapters."""
from __future__ import annotations

import datetime as _dt
import operator
import time as _time
from typing import Any, Dict, Optional, Union, overload

from . import _core as c
from ._core import Fields, NS_PER_DAY

_EPOCH = _dt.datetime(1970, 1, 1, tzinfo=_dt.timezone.utc)
_EPOCH_NAIVE = _dt.datetime(1970, 1, 1)
_FORMS = ("stamp", "date", "restricted", "url", "short", "time", "clock", "mjd", "iso")


def _int(value: Any, what: str) -> int:
    if isinstance(value, bool) or isinstance(value, float):
        raise TypeError(f"{what} must be an integer, not {type(value).__name__} "
                        "(EMT never takes binary floating point)")
    try:
        return operator.index(value)
    except TypeError:
        raise TypeError(f"{what} must be an integer, not {type(value).__name__}") from None


class Duration:
    """An exact length of time: an integer number of nanoseconds. Immutable and hashable.

    >>> Duration.of(millidays=62, microdays=500)
    Duration(ns=5400000000000)
    >>> str(Duration.of(millidays=62, microdays=500))
    '0.062d'
    >>> Duration(5_400_000_000_000).format("md", 1)
    '62.5md'
    """

    __slots__ = ("_ns",)
    _ns: int

    def __init__(self, ns: int = 0) -> None:
        object.__setattr__(self, "_ns", _int(ns, "ns"))

    def __setattr__(self, name: str, value: Any) -> None:
        raise AttributeError("Duration is immutable")

    def __reduce__(self) -> Any:
        return (Duration, (self._ns,))

    @classmethod
    def of(cls, days: int = 0, millidays: int = 0, microdays: int = 0, ns: int = 0, *,
           decidays: int = 0, centidays: int = 0) -> "Duration":
        """Build from whole days, decidays (2 h 24 min), centidays (14 min 24 s), millidays
        (86.4 s), microdays (86.4 ms) and nanoseconds.

        >>> Duration.of(centidays=2) == 2 * CENTIDAY
        True
        """
        return cls(_int(days, "days") * NS_PER_DAY + _int(decidays, "decidays") * c.NS_PER_DECIDAY
                   + _int(centidays, "centidays") * c.NS_PER_CENTIDAY
                   + _int(millidays, "millidays") * c.NS_PER_MILLIDAY
                   + _int(microdays, "microdays") * c.NS_PER_MICRODAY + _int(ns, "ns"))

    @classmethod
    def parse(cls, text: str) -> "Duration":
        """Strictly parse ``'0.0625d'``, ``'62.5md'``, ``'10ud'`` or ``'-1.5d'``.
        ``Duration.parse(d.format("d", 14)) == d`` for every nanosecond duration.

        >>> Duration.parse("62.5md") == Duration.of(millidays=62, microdays=500)
        True
        """
        return cls(c.parse_duration(text))

    @classmethod
    def parse_words(cls, text: str) -> "Duration":
        """Strictly read a duration in words: ``'2 centi'``, ``'1 deciday'``, ``'0.5 days'``.

        >>> Duration.parse_words("2 centi") == Duration.parse("2cd") == 2 * CENTIDAY
        True
        """
        return cls(c.parse_duration_words(text))

    @classmethod
    def from_timedelta(cls, td: _dt.timedelta) -> "Duration":
        """Exact: a ``timedelta`` is a whole number of microseconds."""
        return cls(_td_ns(td))

    def to_timedelta(self) -> _dt.timedelta:
        """Truncated toward zero to the microsecond."""
        us = abs(self._ns) // 1000
        return _dt.timedelta(microseconds=-us if self._ns < 0 else us)

    @property
    def ns(self) -> int:
        """The length in nanoseconds."""
        return self._ns

    def lossless(self) -> str:
        """The shortest decimal-day text that parses back to exactly this duration (never more
        than 14 digits).

        >>> Duration.of(millidays=62, microdays=500).lossless(), Duration(1).lossless()
        ('0.0625d', '0.00000000000001d')
        """
        for precision in range(0, 15):
            text = c.format_duration(self._ns, "d", precision)
            if c.parse_duration(text) == self._ns:
                return text
        raise AssertionError("14 digits always carry a nanosecond")  # pragma: no cover

    def format(self, unit: str = "d", precision: int = 3) -> str:
        """``'0.062d'``, ``'62.5md'`` or ``'62500ud'``. Truncated toward zero."""
        return c.format_duration(self._ns, unit, precision)

    def words(self, unit: str = "auto", style: str = "short", precision: int = 0) -> str:
        """In words (SPEC section 3b): ``style`` ``short`` gives the everyday ``'2 centi'``,
        ``formal`` gives ``'2 centidays'``. ``unit`` is ``auto`` (the largest unit holding one
        whole) or a symbol; the number is truncated toward zero to ``precision`` decimals.

        >>> half_hour = Duration.of(ns=30 * 60 * 10**9)
        >>> half_hour.words(), half_hour.words(style="formal"), half_hour.words("cd", precision=2)
        ('2 centi', '2 centidays', '2.08 centi')
        """
        return c.duration_words(self._ns, unit, style, precision)

    def __str__(self) -> str:
        return c.format_duration(self._ns)

    def __repr__(self) -> str:
        return f"Duration(ns={self._ns})"

    def __hash__(self) -> int:
        return hash(("emt.Duration", self._ns))

    def __eq__(self, other: object) -> bool:
        return self._ns == other._ns if isinstance(other, Duration) else NotImplemented

    def __lt__(self, other: "Duration") -> bool:
        return self._ns < other._ns if isinstance(other, Duration) else NotImplemented

    def __le__(self, other: "Duration") -> bool:
        return self._ns <= other._ns if isinstance(other, Duration) else NotImplemented

    def __gt__(self, other: "Duration") -> bool:
        return self._ns > other._ns if isinstance(other, Duration) else NotImplemented

    def __ge__(self, other: "Duration") -> bool:
        return self._ns >= other._ns if isinstance(other, Duration) else NotImplemented

    def __bool__(self) -> bool:
        return self._ns != 0

    def __neg__(self) -> "Duration":
        return Duration(-self._ns)

    def __abs__(self) -> "Duration":
        return Duration(abs(self._ns))

    def __add__(self, other: Union["Duration", _dt.timedelta]) -> "Duration":
        ns = _duration_ns(other)
        return NotImplemented if ns is None else Duration(self._ns + ns)

    __radd__ = __add__

    def __sub__(self, other: Union["Duration", _dt.timedelta]) -> "Duration":
        ns = _duration_ns(other)
        return NotImplemented if ns is None else Duration(self._ns - ns)

    def __rsub__(self, other: _dt.timedelta) -> "Duration":
        ns = _duration_ns(other)
        return NotImplemented if ns is None else Duration(ns - self._ns)

    def __mul__(self, n: int) -> "Duration":
        if isinstance(n, bool) or not isinstance(n, int):
            return NotImplemented
        return Duration(self._ns * n)

    __rmul__ = __mul__

    @overload
    def __floordiv__(self, other: int) -> "Duration": ...
    @overload
    def __floordiv__(self, other: "Duration") -> int: ...

    def __floordiv__(self, other: Union[int, "Duration"]) -> Union["Duration", int]:
        if isinstance(other, Duration):
            return self._ns // other._ns
        if isinstance(other, bool) or not isinstance(other, int):
            return NotImplemented
        return Duration(self._ns // other)

    def __mod__(self, other: "Duration") -> "Duration":
        return Duration(self._ns % other._ns) if isinstance(other, Duration) else NotImplemented


def _duration_ns(x: object) -> Optional[int]:
    if isinstance(x, Duration):
        return x._ns
    if isinstance(x, _dt.timedelta):
        return _td_ns(x)
    return None


def _td_ns(td: _dt.timedelta) -> int:
    # from the three integer fields, not `td // timedelta(microseconds=1)`: subclasses such as
    # pendulum.Duration override the operators
    return ((td.days * 86_400 + td.seconds) * 1_000_000 + td.microseconds) * 1_000


#: One day, one week, one milliday (86.4 s) and one microday (86.4 ms).
DAY = Duration(NS_PER_DAY)
WEEK = Duration(7 * NS_PER_DAY)
DECIDAY = Duration(c.NS_PER_DECIDAY)
CENTIDAY = Duration(c.NS_PER_CENTIDAY)
MILLIDAY = Duration(c.NS_PER_MILLIDAY)
MICRODAY = Duration(c.NS_PER_MICRODAY)


class EMT:
    """One instant of Earth Metric Time: an integer count of nanoseconds since the Unix epoch.

    Immutable, hashable, totally ordered. There is deliberately no ``year`` attribute:
    the year number is the ISO week-numbering year and is called ``week_year``.

    >>> t = EMT.parse("2026@346.53412")
    >>> t.week_year, t.day, t.weekday, t.week, t.quarter       # 0-based, for arithmetic
    (2026, 346, 3, 49, 3)
    >>> t.weekday_name, t.iso_week, t.quarter_number           # 1-based, for display
    ('Thursday', 50, 4)
    >>> str(t), t.stamp(3), t.date(), t.time(), t.mjd(3)
    ('2026@346.53412', '2026@346.534', '2026@346', '534emt', 'mjd61384.534')
    >>> f"{t:.3} / {t:time.5} / {t:date}"
    '2026@346.534 / 534.12emt / 2026@346'
    >>> t.to_iso(0)
    '2026-12-10T12:49:07Z'
    """

    __slots__ = ("_ns", "_f")
    _ns: int
    _f: Optional[Fields]

    def __init__(self, unix_ns: int) -> None:
        object.__setattr__(self, "_ns", _int(unix_ns, "unix_ns"))
        object.__setattr__(self, "_f", None)

    def __setattr__(self, name: str, value: Any) -> None:
        raise AttributeError("EMT is immutable")

    def __reduce__(self) -> Any:
        return (type(self), (self._ns,))

    # ----- constructors -----

    @classmethod
    def now(cls) -> "EMT":
        """The current instant, from ``time.time_ns()``."""
        return cls(_time.time_ns())

    @classmethod
    def from_unix_ns(cls, ns: int) -> "EMT":
        return cls(ns)

    @classmethod
    def from_unix_us(cls, us: int) -> "EMT":
        return cls(_int(us, "us") * 1_000)

    @classmethod
    def from_unix_ms(cls, ms: int) -> "EMT":
        return cls(_int(ms, "ms") * 1_000_000)

    @classmethod
    def from_unix_seconds(cls, seconds: int) -> "EMT":
        """Whole POSIX seconds. Floats are refused; use ``time.time_ns()`` and :meth:`from_unix_ns`."""
        return cls(_int(seconds, "seconds") * 1_000_000_000)

    @classmethod
    def of(cls, week_year: int, day: int = 0, ns_of_day: int = 0) -> "EMT":
        """From EMT fields. ``ValueError`` if the day does not exist in that week-year.

        >>> EMT.of(2026, 346).to_iso(0)
        '2026-12-10T00:00:00Z'
        """
        return cls(c.to_unix_ns(_int(week_year, "week_year"), _int(day, "day"), _int(ns_of_day, "ns_of_day")))

    @classmethod
    def from_mjd(cls, mjd_day: int, ns_of_day: int = 0) -> "EMT":
        """From a whole Modified Julian Day number plus nanoseconds into that day."""
        ns_of_day = _int(ns_of_day, "ns_of_day")
        if not 0 <= ns_of_day < NS_PER_DAY:
            raise ValueError("time of day out of range")
        return cls((_int(mjd_day, "mjd_day") - c.MJD_UNIX_EPOCH) * NS_PER_DAY + ns_of_day)

    @classmethod
    def parse(cls, text: str) -> "EMT":
        """Strictly parse a stamp, restricted form or day count; the result is the earliest
        nanosecond of the interval the text names. 14 or more digits carry an instant exactly:
        ``EMT.parse(t.stamp(14)) == t``.

        >>> EMT.parse("2026@346.534") == EMT.parse("2026emt346.534") == EMT.parse("mjd61384.534")
        True
        """
        return cls(c.parse(text))

    @classmethod
    def parse_url(cls, text: str) -> "EMT":
        """Like :meth:`parse`, also accepting ``%40`` for ``@``: ``'2026%40346.534'``."""
        return cls(c.parse_url(text))

    @classmethod
    def parse_words(cls, text: str) -> "EMT":
        """Strictly read a date written out in words (SPEC section 3a); the result is 00:00 UTC
        of that day.

        >>> EMT.parse_words("the 11th Thursday of Q4 2026").date()
        '2026@346'
        >>> EMT.parse_words("the 1st Thursday of Spring 2026").date()
        '2026@094'
        """
        return cls(c.to_unix_ns(*c.parse_words(text)))

    @classmethod
    def from_iso(cls, text: str) -> "EMT":
        """From ISO 8601 / RFC 3339 text, exact to the nanosecond. No offset means UTC.

        >>> EMT.from_iso("2027-01-01T00:00:00Z").stamp(3)   # week-year 2026, not 2027
        '2026@368.000'
        """
        return cls(c.parse_iso(text))

    @classmethod
    def from_datetime(cls, dt: _dt.datetime) -> "EMT":
        """From a ``datetime``. Aware values are converted exactly; **naive values are taken as UTC**
        (EMT never consults the local time zone)."""
        if not isinstance(dt, _dt.datetime):
            raise TypeError("from_datetime() needs a datetime.datetime")
        # Plain-datetime arithmetic on the wall-clock fields: subclasses (pendulum, pandas)
        # override subtraction in ways that are not exact.
        wall = _dt.datetime(dt.year, dt.month, dt.day, dt.hour, dt.minute, dt.second, dt.microsecond)
        delta = wall - _EPOCH_NAIVE
        offset = dt.utcoffset()
        if offset is not None:
            delta -= offset
        return cls(_td_ns(delta))

    @classmethod
    def from_date(cls, d: _dt.date) -> "EMT":
        """00:00 UTC at the start of a Gregorian ``date``."""
        if isinstance(d, _dt.datetime) or not isinstance(d, _dt.date):
            raise TypeError("from_date() needs a datetime.date")
        return cls((d.toordinal() - 719163) * NS_PER_DAY)

    @classmethod
    def from_any(cls, value: Any) -> "EMT":
        """Best-effort conversion of the things people actually have in hand.

        Accepts an :class:`EMT`, EMT text (stamp / restricted / ``mjd``), ISO 8601 text,
        ``datetime`` (naive = UTC), ``date``, ``numpy.datetime64``, ``pandas.Timestamp``,
        ``arrow.Arrow`` and ``pendulum.DateTime``. Bare numbers are refused as ambiguous.
        """
        if isinstance(value, EMT):
            return value
        if isinstance(value, str):
            try:
                return cls(c.parse(value))
            except ValueError:
                pass
            try:
                return cls(c.parse_iso(value))
            except ValueError:
                raise ValueError(f"neither an Earth Metric Time string nor ISO 8601: {value!r}") from None
        root = type(value).__module__.split(".")[0]
        if root == "pandas":
            from . import pandas as _pd
            return _pd.from_timestamp(value)
        if root == "numpy":
            from . import numpy as _np
            return _np.from_datetime64(value)
        if root == "arrow":
            return cls.from_datetime(value.datetime)
        if isinstance(value, _dt.datetime):
            return cls.from_datetime(value)
        if isinstance(value, _dt.date):
            return cls.from_date(value)
        raise TypeError(f"cannot convert {type(value).__name__} to EMT")

    # ----- fields -----

    @property
    def unix_ns(self) -> int:
        """Nanoseconds since 1970-01-01T00:00:00Z (the canonical instant)."""
        return self._ns

    @property
    def fields(self) -> Fields:
        """All fields as a named tuple (``._asdict()`` gives a dict)."""
        f = self._f
        if f is None:
            f = c.from_unix_ns(self._ns)
            object.__setattr__(self, "_f", f)
        return f

    @property
    def week_year(self) -> int:
        """The ISO 8601 week-numbering year. It is NOT the Gregorian year around New Year."""
        return self.fields.week_year

    @property
    def day(self) -> int:
        """Day of the week-year, counted from 0 (0-363, or 0-370 in a long year)."""
        return self.fields.day

    @property
    def ns_of_day(self) -> int:
        """Nanoseconds since 00:00 UTC."""
        return self._ns % NS_PER_DAY

    @property
    def weekday(self) -> int:
        """0 = Monday ... 6 = Sunday."""
        return self.fields.weekday

    @property
    def week(self) -> int:
        """Week of the week-year, counted from 0 (ISO week number minus 1)."""
        return self.fields.week

    @property
    def quarter(self) -> int:
        """0-3; the value 4 means the leap week (days 364-370), which belongs to no quarter."""
        return self.fields.quarter

    @property
    def leap_week(self) -> bool:
        return self.fields.leap_week

    @property
    def long_year(self) -> bool:
        """True if this week-year has 371 days."""
        return self.fields.long_year

    @property
    def mjd_day(self) -> int:
        """Modified Julian Day number (an integer)."""
        return self._ns // NS_PER_DAY + c.MJD_UNIX_EPOCH

    @property
    def unix_day(self) -> int:
        """Whole days since 1970-01-01 (floored)."""
        return self._ns // NS_PER_DAY

    @property
    def millidays(self) -> int:
        """Whole millidays elapsed today, 0-999: the three digits of ``534emt``."""
        return self._ns % NS_PER_DAY // c.NS_PER_MILLIDAY

    @property
    def iso_week(self) -> int:
        """ISO 8601 week number, 1-53 (``week + 1``)."""
        return self.fields.week + 1

    @property
    def iso_weekday(self) -> int:
        """ISO 8601 weekday, 1 = Monday ... 7 = Sunday (``weekday + 1``)."""
        return self.fields.weekday + 1

    @property
    def weekday_name(self) -> str:
        """``'Monday'`` ... ``'Sunday'``."""
        return c.WEEKDAY_NAMES[self.fields.weekday]

    @property
    def quarter_number(self) -> Optional[int]:
        """The quarter as it is displayed, 1-4 (``quarter + 1``); ``None`` in the leap week."""
        f = self.fields
        return None if f.leap_week else f.quarter + 1

    @property
    def week_of_quarter(self) -> Optional[int]:
        """Week within the quarter as it is displayed, 1-13; ``None`` in the leap week."""
        f = self.fields
        return None if f.leap_week else (f.day % 91) // 7 + 1

    @property
    def moon(self) -> Optional[int]:
        """Four-week moon, 1-13 (SPEC section 3a, draft 7); ``None`` in the leap week."""
        f = self.fields
        return None if f.leap_week else f.day // 28 + 1

    @property
    def day_of_moon(self) -> Optional[int]:
        """Day of the moon, 1-28; ``None`` in the leap week. Every moon begins on a Monday."""
        f = self.fields
        return None if f.leap_week else f.day % 28 + 1

    @property
    def labels(self) -> c.Labels:
        """All 1-based display labels (SPEC section 3a) as a named tuple.

        >>> EMT.parse("2026@346").labels
        Labels(iso_week=50, iso_weekday=4, quarter_number=4, week_of_quarter=11, weekday_name='Thursday', leap_week=False, moon=13, day_of_moon=11)
        """
        f = self.fields
        return c.labels(f.week_year, f.day)

    @property
    def year_length(self) -> int:
        """Days in this week-year: 364 or 371."""
        return 371 if self.fields.long_year else 364

    def as_dict(self) -> Dict[str, Any]:
        """The fields as a plain dict, ready for a JSON log record."""
        return self.fields._asdict()

    # ----- written forms -----

    def stamp(self, precision: int = 5) -> str:
        """``'2026@346.53412'``: the canonical date and time. Truncated, never rounded."""
        return c.format_stamp(self._ns, precision)

    def date(self) -> str:
        """``'2026@346'``: the whole day."""
        return c.format_date(self._ns)

    def restricted(self, precision: int = 5) -> str:
        """``'2026emt346.53412'``: the only fallback where ``@`` is not allowed."""
        return c.format_restricted(self._ns, precision)

    def url(self, precision: int = 5) -> str:
        """``'2026%40346.53412'``: for a URL path or query (never directly after ``//``)."""
        return c.format_url(self._ns, precision)

    def short(self, precision: int = 3) -> str:
        """``'@346.534'``: display only. Never stored, exchanged or parsed."""
        return c.format_short(self._ns, precision)

    def time(self, precision: int = 3) -> str:
        """``'534emt'`` / ``'534.12emt'``: the time of day alone."""
        return c.format_time(self._ns, precision)

    def clock(self, precision: int = 3) -> str:
        """``'.534'``: clock faces only."""
        return c.format_clock(self._ns, precision)

    def mjd(self, precision: int = 5) -> str:
        """``'mjd61384.53412'``: the labelled Modified Julian Date."""
        return c.format_mjd(self._ns, precision)

    def spoken(self) -> str:
        """The time of day as it is said in English: ``'five thirty-four E M T'``."""
        return c.spoken(self.millidays)

    def words(self, style: str = "quarter") -> str:
        """The date written out in English (SPEC section 3a). ``style`` is ``quarter``
        (default), ``season``, ``year``, ``week``, ``day`` or ``display``.

        >>> t = EMT.parse("2026@346.534")
        >>> t.words(), t.words("year"), t.words("week")
        ('the 11th Thursday of Q4 2026', 'the 50th Thursday of 2026', 'Thursday of week 50, 2026')
        >>> t.words("season"), t.words("day"), t.words("display")
        ('the 11th Thursday of Fall 2026', '2026 day 346', 'Thursday · week 50 · Q4')
        >>> t.words("moon"), EMT.parse("2026@367").words()
        ('moon 13, day 11, 2026', 'leap Thursday 2026')
        """
        f = self.fields
        return c.words(f.week_year, f.day, style)

    def next_quarterly(self, n: int, iso_weekday: int) -> "EMT":
        """Start (00:00 UTC) of the next ``n``-th given weekday of a quarter strictly after this
        instant; ``n`` is 1-13 or -1..-13 (from the end), ``iso_weekday`` 1 = Monday.

        >>> EMT.parse("2026@346.534").next_quarterly(3, 1).words()   # every third Monday of the quarter
        'the 3rd Monday of Q1 2027'
        """
        return type(self)(c.next_quarterly(self._ns, n, iso_weekday))

    def to_iso(self, precision: int = 9) -> str:
        """ISO 8601 UTC text, e.g. for the timestamp field of a log record."""
        return c.format_iso(self._ns, precision)

    def __str__(self) -> str:
        return c.format_stamp(self._ns)

    def __repr__(self) -> str:
        return f"EMT(unix_ns={self._ns})"

    def __format__(self, spec: str) -> str:
        """``format(t, ".3")``, ``f"{t:time}"``, ``f"{t:mjd.3}"``: ``[form][.precision]`` where form
        is stamp, date, restricted, url, short, time, clock, mjd or iso."""
        if not spec:
            return str(self)
        form, dot, digits = spec.partition(".")
        form = form or "stamp"
        if form not in _FORMS or (dot and not (digits.isascii() and digits.isdigit())) or \
                (form == "date" and dot):
            raise ValueError(f"invalid EMT format spec {spec!r}")
        if form == "date":
            return self.date()
        method = self.to_iso if form == "iso" else getattr(self, form)
        return str(method(int(digits)) if dot else method())

    # ----- stdlib conversions -----

    def to_unix_seconds(self) -> int:
        """Whole POSIX seconds, floored."""
        return self._ns // 1_000_000_000

    def to_unix_ms(self) -> int:
        """Whole milliseconds since the Unix epoch, floored."""
        return self._ns // 1_000_000

    def to_datetime(self) -> _dt.datetime:
        """An aware UTC ``datetime``, truncated (floored) to the microsecond.

        ``OverflowError`` outside ``datetime``'s range (Gregorian years 1-9999)."""
        try:
            return _EPOCH + _dt.timedelta(microseconds=self._ns // 1000)
        except OverflowError:
            raise OverflowError(f"{self.stamp()} is outside the range of datetime") from None

    def to_date(self) -> _dt.date:
        """The Gregorian ``date`` (UTC) containing this instant."""
        try:
            return _dt.date.fromordinal(self._ns // NS_PER_DAY + 719163)
        except (OverflowError, ValueError):
            raise OverflowError(f"{self.stamp()} is outside the range of date") from None

    # ----- arithmetic -----

    def plus_days(self, n: int) -> "EMT":
        return type(self)(self._ns + _int(n, "n") * NS_PER_DAY)

    def plus_weeks(self, n: int) -> "EMT":
        return type(self)(self._ns + _int(n, "n") * 7 * NS_PER_DAY)

    def plus_years(self, n: int, overflow: str = "clamp") -> "EMT":
        """Same day number and time of day, ``n`` week-years on.

        A leap-week day (364-370) landing in a short year clamps to day 363;
        ``overflow="raise"`` raises ``ValueError`` instead.

        >>> EMT.parse("2026@370.5").plus_years(1).stamp(1)
        '2027@363.5'
        """
        f = self.fields
        y, d = c.plus_years(f.week_year, f.day, _int(n, "n"), overflow)
        return type(self)(c.to_unix_ns(y, d, f.ns_of_day))

    def start_of_day(self) -> "EMT":
        return type(self)(self._ns - self._ns % NS_PER_DAY)

    def start_of_week(self) -> "EMT":
        """Monday 00:00 UTC of this week."""
        return type(self)((self._ns // NS_PER_DAY - self.fields.weekday) * NS_PER_DAY)

    def start_of_week_year(self) -> "EMT":
        """Day 0 of this week-year."""
        return type(self)(c.year_start(self.fields.week_year) * NS_PER_DAY)

    def truncate(self, precision: int) -> "EMT":
        """What ``EMT.parse(self.stamp(precision))`` gives: the earliest instant of the interval
        that the stamp names."""
        c._precision(precision)
        unit = 10**precision
        rem = self._ns % NS_PER_DAY
        return type(self)(self._ns - rem + c._earliest(rem * unit // NS_PER_DAY, unit))

    def lossless(self) -> str:
        """The shortest stamp that parses back to exactly this instant (never more than 14
        digits): use it, or ``unix_ns``, when text must not lose precision.

        >>> EMT.parse("2026@346.534").lossless(), EMT(1).lossless()
        ('2026@346.534', '1970@003.00000000000001')
        """
        for precision in range(0, 15):
            text = c.format_stamp(self._ns, precision)
            if c.parse(text) == self._ns:
                return text
        raise AssertionError("14 digits always carry a nanosecond")  # pragma: no cover

    @overload
    def __sub__(self, other: "EMT") -> Duration: ...
    @overload
    def __sub__(self, other: Union[Duration, _dt.timedelta]) -> "EMT": ...

    def __sub__(self, other: Union["EMT", Duration, _dt.timedelta]) -> Union["EMT", Duration]:
        if isinstance(other, EMT):
            return Duration(self._ns - other._ns)
        ns = _duration_ns(other)
        return NotImplemented if ns is None else type(self)(self._ns - ns)

    def __add__(self, other: Union[Duration, _dt.timedelta]) -> "EMT":
        ns = _duration_ns(other)
        return NotImplemented if ns is None else type(self)(self._ns + ns)

    __radd__ = __add__

    def __hash__(self) -> int:
        return hash(("emt.EMT", self._ns))

    def __eq__(self, other: object) -> bool:
        return self._ns == other._ns if isinstance(other, EMT) else NotImplemented

    def __lt__(self, other: "EMT") -> bool:
        return self._ns < other._ns if isinstance(other, EMT) else NotImplemented

    def __le__(self, other: "EMT") -> bool:
        return self._ns <= other._ns if isinstance(other, EMT) else NotImplemented

    def __gt__(self, other: "EMT") -> bool:
        return self._ns > other._ns if isinstance(other, EMT) else NotImplemented

    def __ge__(self, other: "EMT") -> bool:
        return self._ns >= other._ns if isinstance(other, EMT) else NotImplemented


def parse_datetime(text: str) -> _dt.datetime:
    """Strictly parse EMT text straight to an aware UTC ``datetime``: the earliest *microsecond*
    inside the named interval, so ``parse_datetime(EMT.from_datetime(d).stamp(11)) == d``.

    (``EMT.parse(text).to_datetime()`` applies the rule at nanosecond resolution and then
    floors, which can land one microsecond early.)"""
    us = c.parse_ticks(text, 86_400_000_000)
    try:
        return _EPOCH + _dt.timedelta(microseconds=us)
    except OverflowError:
        raise OverflowError(f"{text!r} is outside the range of datetime") from None


def now() -> EMT:
    """The current instant: ``earthmetrictime.now().stamp(3)``."""
    return EMT(_time.time_ns())
