"""NumPy adapter: ``numpy.datetime64`` scalars and vectorised arrays.

    >>> import numpy as np
    >>> import earthmetrictime.numpy as emt_np
    >>> a = np.array(["2026-12-10T12:48:57.6", "2027-01-01"], dtype="datetime64[ms]")
    >>> emt_np.format_stamp(a, 3)
    array(['2026@346.534', '2026@368.000'], dtype='<U12')
    >>> emt_np.week_year(a), emt_np.day(a)
    (array([2026, 2026]), array([346, 368]))

Everything is int64 arithmetic with floor division; nothing passes through floating point.
``datetime64`` values are POSIX/UTC by definition, so there is no time-zone handling here.
"""
from __future__ import annotations

from typing import Any, Dict, Optional, Tuple

import numpy as np

from . import _core as c
from ._instant import EMT

__all__ = [
    "from_datetime64", "to_datetime64", "fields", "week_year", "day", "ns_of_day", "weekday",
    "week", "quarter", "leap_week", "long_year", "mjd_day", "format_stamp", "format_date",
    "format_restricted", "format_url", "format_short", "format_time", "format_clock",
    "format_mjd", "parse", "from_fields",
]

_DAY = c.NS_PER_DAY
#: datetime64 units finer than a day: (units per day, ns per unit).
_SUBDAY = {
    "h": (24, 3_600_000_000_000), "m": (1440, 60_000_000_000), "s": (86_400, 1_000_000_000),
    "ms": (86_400_000, 1_000_000), "us": (86_400_000_000, 1_000), "ns": (_DAY, 1),
}
_NS_PER = {"s": 1_000_000_000, "ms": 1_000_000, "us": 1_000, "ns": 1}
_I8 = np.int64


# ---------- scalars ----------

def from_datetime64(value: Any) -> EMT:
    """``numpy.datetime64`` (any unit) -> :class:`EMT`, exactly. ``NaT`` raises ``ValueError``."""
    v = np.datetime64(value)
    if np.isnat(v):
        raise ValueError("NaT is not an instant")
    unix_day, ns_of_day, _ = _split(np.asarray(v).reshape(1))
    return EMT(int(unix_day[0]) * _DAY + int(ns_of_day[0]))


def to_datetime64(t: EMT, unit: str = "ns") -> "np.datetime64":
    """:class:`EMT` -> ``numpy.datetime64[unit]`` (``ns``, ``us``, ``ms`` or ``s``), floored.

    ``OverflowError`` if the instant does not fit in 64 bits at that unit
    (``ns`` covers 1677-09-21 to 2262-04-11)."""
    if unit not in _NS_PER:
        raise ValueError("unit must be 'ns', 'us', 'ms' or 's'")
    n = t.unix_ns // _NS_PER[unit]
    if not -(2**63) < n < 2**63:
        raise OverflowError(f"{t.stamp()} does not fit in datetime64[{unit}]")
    return np.datetime64(n, unit)  # type: ignore[call-overload, no-any-return]


# ---------- vectorised calendar ----------

def _split(values: Any) -> Tuple["np.ndarray[Any, Any]", "np.ndarray[Any, Any]", Optional["np.ndarray[Any, Any]"]]:
    """Any datetime64 array -> (unix_day int64, ns_of_day int64, NaT mask or None)."""
    a = np.asarray(values)
    if a.dtype.kind != "M":
        raise TypeError(f"expected a datetime64 array, got dtype {a.dtype} "
                        "(integers are ambiguous: use arr.astype('datetime64[ns]'))")
    unit, step = np.datetime_data(a.dtype)
    if unit == "generic":
        raise TypeError("datetime64 array has no unit")
    mask: Optional["np.ndarray[Any, Any]"] = np.isnat(a)
    if mask is not None and not mask.any():
        mask = None
    if unit in _SUBDAY and step == 1:
        per_day, ns_per = _SUBDAY[unit]
        v = a.view(_I8)
        if mask is not None:
            v = np.where(mask, 0, v)
        unix_day = np.floor_divide(v, per_day)
        ns_of_day = (v - unix_day * per_day) * ns_per
    else:
        if mask is not None:
            a = np.where(mask, np.datetime64(0, "D").astype(a.dtype), a)
        d = a.astype("datetime64[D]")  # floors
        unix_day = d.view(_I8)
        if unit in ("Y", "M", "W", "D"):
            ns_of_day = np.zeros(a.shape, dtype=_I8)
        else:  # multi-step units, or finer than a nanosecond
            ns_of_day = (a - d).astype("timedelta64[ns]").view(_I8)
    return unix_day, ns_of_day, mask


def _civil_year(unix_day: Any) -> Any:
    z = unix_day + 719468
    era = np.floor_divide(z, 146097)
    doe = z - era * 146097
    yoe = (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365
    doy = doe - (365 * yoe + yoe // 4 - yoe // 100)
    return yoe + era * 400 + (doy >= 306)  # doy counts from 1 March; 306 = 1 January


def _year_start(week_year: Any) -> Any:
    y = week_year - 1  # 4 January belongs to the March-based year before
    era = np.floor_divide(y, 400)
    yoe = y - era * 400
    jan4 = era * 146097 + yoe * 365 + yoe // 4 - yoe // 100 + 309 - 719468
    return jan4 - np.mod(jan4 + 3, 7)


class _Cal:
    """Lazily computed fields of an array of instants."""

    def __init__(self, values: Any) -> None:
        self.unix_day, self.ns_of_day, self.mask = _split(values)
        self._wy: Any = None
        self._day: Any = None
        self._start: Any = None

    @property
    def weekday(self) -> Any:
        return np.mod(self.unix_day + 3, 7)

    def _calendar(self) -> None:
        if self._wy is None:
            wd = np.mod(self.unix_day + 3, 7)
            self._wy = _civil_year(self.unix_day - wd + 3)
            self._start = _year_start(self._wy)
            self._day = self.unix_day - self._start

    @property
    def week_year(self) -> Any:
        self._calendar()
        return self._wy

    @property
    def day(self) -> Any:
        self._calendar()
        return self._day

    @property
    def week(self) -> Any:
        return self.day // 7

    @property
    def quarter(self) -> Any:
        return self.day // 91

    @property
    def leap_week(self) -> Any:
        return self.day >= 364

    @property
    def long_year(self) -> Any:
        self._calendar()
        return _year_start(self._wy + 1) - self._start == 371

    @property
    def mjd_day(self) -> Any:
        return self.unix_day + c.MJD_UNIX_EPOCH

    # ----- formatting: fixed-width ASCII buffers, no Python-level loop over rows -----

    def frac(self, precision: int) -> Any:
        """floor(ns_of_day * 10**precision / NS_PER_DAY) as int64, without overflow."""
        out = np.zeros(self.ns_of_day.shape, dtype=_I8)
        r = self.ns_of_day
        left = precision
        while left:
            k = min(left, 5)  # 86.4e12 * 1e5 < 2**63
            t = r * 10**k
            q = t // _DAY
            r = t - q * _DAY
            out = out * 10**k + q
            left -= k
        return out

    def stamp(self, precision: int, sep: str) -> Any:
        c._precision(precision)
        wy = self.week_year
        tail = self._day_frac_parts(sep, precision)
        if wy.size and (wy.min() < 0 or wy.max() > 9999):  # variable-width years: slower path
            return np.char.add(_year_text(wy), _assemble(wy.shape, tail))
        return _assemble(wy.shape, [("", wy, 4)] + tail)

    def _day_frac_parts(self, lead: str, precision: int) -> Any:
        parts = [(lead, None, 0), ("", self.day, 3)]
        if precision:
            parts += [(".", self.frac(precision), precision)]
        return parts

    def short(self, precision: int) -> Any:
        c._precision(precision)
        return _assemble(self.day.shape, self._day_frac_parts("@", precision))

    def time(self, precision: int) -> Any:
        if precision < 3:
            raise ValueError("a time alone has at least three digits")
        c._precision(precision, 3)
        f = self.frac(precision)
        scale = 10 ** (precision - 3)
        parts = [("", f // scale, 3)]
        if precision > 3:
            parts += [(".", f % scale, precision - 3)]
        return _assemble(f.shape, parts + [("emt", None, 0)])

    def clock(self, precision: int) -> Any:
        c._precision(precision, 1)
        return _assemble(self.ns_of_day.shape, [(".", self.frac(precision), precision)])

    def mjd(self, precision: int) -> Any:
        c._precision(precision)
        mjd, f = self.mjd_day, self.frac(precision)
        neg = mjd < 0
        # truncation is toward minus infinity, so a negative value borrows from the whole part
        whole = np.where(neg, np.where(f == 0, -mjd, -mjd - 1), mjd)
        out = np.char.add(np.where(neg, "mjd-", "mjd"), whole.astype("U"))
        if precision:
            f = np.where(neg & (f != 0), 10**precision - f, f)
            out = np.char.add(out, _assemble(f.shape, [(".", f, precision)]))
        return out


def _year_text(wy: Any) -> Any:
    """'-0044', '2026', '12000': four digits at least, a minus sign for negative years."""
    a = np.abs(wy)
    widest = max(4, len(str(int(a.max()))))
    out = np.empty(wy.shape, dtype=f"U{widest}")
    for k in range(4, widest + 1):
        sel = a < 10**k
        if k > 4:
            sel &= a >= 10 ** (k - 1)
        if sel.any():
            out[sel] = _assemble((int(sel.sum()),), [("", a[sel], k)])
    return np.char.add(np.where(wy < 0, "-", ""), out)


def _digit_table(k: int) -> Any:
    """Row i holds the k ASCII digits of i, zero-padded: lets k digits be written per lookup."""
    table = np.empty((10**k, k), dtype=np.uint8)
    v = np.arange(10**k)
    for j in range(k - 1, -1, -1):
        v, d = np.divmod(v, 10)
        table[:, j] = d + 48
    return table


_TABLES = {k: _digit_table(k) for k in (1, 2, 3, 4)}


def _assemble(shape: Tuple[int, ...], parts: Any) -> Any:
    """Build a fixed-width string array from (literal, int array or None, digit width) parts."""
    width = sum(len(lit) + w for lit, _, w in parts)
    n = int(np.prod(shape))
    if width == 0:
        return np.full(shape, "", dtype="U1")
    buf = np.empty((n, width), dtype=np.uint8)
    col = 0
    for lit, vals, w in parts:
        for ch in lit:
            buf[:, col] = ord(ch)
            col += 1
        if vals is not None:
            v = vals.reshape(n)
            end = col + w
            left = w
            while left:  # four digits per table lookup, from the right
                k = min(left, 4)
                if left > 4:
                    v, chunk = np.divmod(v, 10**k)
                else:
                    chunk = v
                buf[:, end - k:end] = _TABLES[k][chunk]
                end -= k
                left -= k
            col += w
    # widen ASCII bytes to UCS-4 code units and reinterpret: ten times faster than S -> U astype
    return buf.astype(np.uint32).view(f"U{width}").reshape(shape)


def _need_no_nat(cal: _Cal) -> _Cal:
    if cal.mask is not None:
        raise ValueError("array contains NaT; drop or fill it first "
                         "(the pandas adapter handles missing values)")
    return cal


def _cal(values: Any) -> _Cal:
    return _need_no_nat(_Cal(values))


def fields(values: Any) -> Dict[str, "np.ndarray[Any, Any]"]:
    """All fields of a ``datetime64`` array as a dict of arrays (int64, and bool for the flags)."""
    k = _cal(values)
    return {
        "week_year": k.week_year, "day": k.day, "ns_of_day": k.ns_of_day, "weekday": k.weekday,
        "week": k.week, "quarter": k.quarter, "leap_week": k.leap_week,
        "long_year": k.long_year, "mjd_day": k.mjd_day,
    }


def week_year(values: Any) -> "np.ndarray[Any, Any]":
    """The ISO week-numbering year of each element. NOT the Gregorian year."""
    return _cal(values).week_year  # type: ignore[no-any-return]


def day(values: Any) -> "np.ndarray[Any, Any]":
    return _cal(values).day  # type: ignore[no-any-return]


def ns_of_day(values: Any) -> "np.ndarray[Any, Any]":
    return _cal(values).ns_of_day


def weekday(values: Any) -> "np.ndarray[Any, Any]":
    """0 = Monday ... 6 = Sunday."""
    return _cal(values).weekday  # type: ignore[no-any-return]


def week(values: Any) -> "np.ndarray[Any, Any]":
    return _cal(values).week  # type: ignore[no-any-return]


def quarter(values: Any) -> "np.ndarray[Any, Any]":
    """0-3, or 4 for the leap week."""
    return _cal(values).quarter  # type: ignore[no-any-return]


def leap_week(values: Any) -> "np.ndarray[Any, Any]":
    return _cal(values).leap_week  # type: ignore[no-any-return]


def long_year(values: Any) -> "np.ndarray[Any, Any]":
    return _cal(values).long_year  # type: ignore[no-any-return]


def mjd_day(values: Any) -> "np.ndarray[Any, Any]":
    return _cal(values).mjd_day  # type: ignore[no-any-return]


def format_stamp(values: Any, precision: int = 5) -> "np.ndarray[Any, Any]":
    """``'2026@346.53412'`` for each element (a ``str`` array)."""
    return _cal(values).stamp(precision, "@")  # type: ignore[no-any-return]


def format_date(values: Any) -> "np.ndarray[Any, Any]":
    return _cal(values).stamp(0, "@")  # type: ignore[no-any-return]


def format_restricted(values: Any, precision: int = 5) -> "np.ndarray[Any, Any]":
    return _cal(values).stamp(precision, "emt")  # type: ignore[no-any-return]


def format_url(values: Any, precision: int = 5) -> "np.ndarray[Any, Any]":
    return _cal(values).stamp(precision, "%40")  # type: ignore[no-any-return]


def format_short(values: Any, precision: int = 3) -> "np.ndarray[Any, Any]":
    return _cal(values).short(precision)  # type: ignore[no-any-return]


def format_time(values: Any, precision: int = 3) -> "np.ndarray[Any, Any]":
    return _cal(values).time(precision)  # type: ignore[no-any-return]


def format_clock(values: Any, precision: int = 3) -> "np.ndarray[Any, Any]":
    return _cal(values).clock(precision)  # type: ignore[no-any-return]


def format_mjd(values: Any, precision: int = 5) -> "np.ndarray[Any, Any]":
    return _cal(values).mjd(precision)  # type: ignore[no-any-return]


def from_fields(week_year: Any, day: Any, ns_of_day: Any = 0) -> "np.ndarray[Any, Any]":
    """Arrays of EMT fields -> ``datetime64[ns]``. ``ValueError`` if any day does not exist in its
    week-year; ``OverflowError`` outside the 64-bit nanosecond range (1677-2262)."""
    wy = np.asarray(week_year, dtype=_I8)
    d = np.asarray(day, dtype=_I8)
    n = np.asarray(ns_of_day, dtype=_I8)
    start = _year_start(wy)
    if np.any((d < 0) | (d >= _year_start(wy + 1) - start)):
        raise ValueError("day out of range for week-year")
    if np.any((n < 0) | (n >= _DAY)):
        raise ValueError("time of day out of range")
    unix_day = start + d
    if np.any((unix_day < -106751) | (unix_day > 106750)):
        raise OverflowError("instant does not fit in datetime64[ns]")
    return (unix_day * _DAY + n).astype("datetime64[ns]")  # type: ignore[no-any-return]


def parse(strings: Any, errors: str = "raise") -> "np.ndarray[Any, Any]":
    """Strictly parse an array of stamps / restricted forms / day counts -> ``datetime64[ns]``.

    ``errors="coerce"`` turns invalid strings (and instants outside the 64-bit nanosecond range,
    1677-2262) into ``NaT`` instead of raising. A column of same-length stamps (what
    ``format_stamp`` writes) is parsed in bulk; anything else goes through the strict scalar
    parser element by element. Both give identical results."""
    if errors not in ("raise", "coerce"):
        raise ValueError("errors must be 'raise' or 'coerce'")
    a = np.asarray(strings, dtype=object)
    flat = a.reshape(-1)
    fast = _parse_uniform_stamps(flat)
    if fast is not None:
        return fast.view("datetime64[ns]").reshape(a.shape)  # type: ignore[no-any-return]
    out = np.empty(flat.shape, dtype=_I8)
    nat = np.iinfo(_I8).min
    for i, s in enumerate(flat):
        try:
            if not isinstance(s, str):
                raise c.ParseError(f"not a string: {s!r}")
            ns = c.parse(s)
            if not -(2**63) < ns < 2**63:
                raise OverflowError(f"{s!r} does not fit in datetime64[ns]")
        except (ValueError, OverflowError):
            if errors == "raise":
                raise
            ns = nat
        out[i] = ns
    return out.view("datetime64[ns]").reshape(a.shape)


def _parse_uniform_stamps(flat: Any) -> Any:
    """Fast path for the usual column: every element a valid ``YYYY@DDD[.f]`` stamp of the same
    length (what ``format_stamp`` writes), at most 11 fraction digits, inside the nanosecond
    range. Returns int64 nanoseconds, or ``None`` to send the whole array down the strict scalar
    path, which then accepts the other forms or produces the precise error."""
    n = len(flat)
    if n < 64 or set(map(type, flat)) != {str}:
        return None
    lengths = set(map(len, flat))
    if len(lengths) != 1:
        return None
    width = lengths.pop()
    digits = width - 9
    if not (width == 8 or 1 <= digits <= 11):
        return None
    try:
        text = np.array(flat, dtype=f"U{width}")
    except (ValueError, TypeError):
        return None
    codes = text.view(np.uint32).reshape(n, width)
    if (codes[:, 4] != 64).any() or (width > 8 and (codes[:, 8] != 46).any()):
        return None

    def number(first: int, last: int) -> Any:
        """Columns first..last-1 as one integer per row, or None if any is not an ASCII digit."""
        acc = np.zeros(n, dtype=_I8)
        for j in range(first, last):
            digit = codes[:, j] - np.uint32(48)  # unsigned: anything below '0' wraps far above 9
            if (digit > 9).any():
                return None
            acc = acc * 10 + digit
        return acc

    week_year, day = number(0, 4), number(5, 8)
    frac = number(9, width) if width > 8 else None
    if week_year is None or day is None or (width > 8 and frac is None):
        return None
    start = _year_start(week_year)
    if (day >= _year_start(week_year + 1) - start).any():
        return None
    unix_day = start + day
    if (unix_day < -106751).any() or (unix_day > 106750).any():
        return None  # outside datetime64[ns]: let the scalar path report it
    out = unix_day * _DAY
    if frac is not None:
        # NS_PER_DAY = 2**16 * 3**3 * 5**11, so it is divisible by 10**digits up to 11 digits:
        # the floor in the specification is exact here and no rounding can occur
        out = out + frac * (_DAY // 10**digits)
    return out
