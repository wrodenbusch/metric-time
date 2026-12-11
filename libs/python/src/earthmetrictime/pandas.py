"""pandas adapter: ``Timestamp`` scalars, vectorised ``Series`` / ``DatetimeIndex`` conversion,
and the ``.emt`` accessor.

    >>> import pandas as pd
    >>> import earthmetrictime.pandas          # registers the .emt accessor
    >>> s = pd.Series(pd.to_datetime(["2026-12-10T12:48:57.6Z", "2027-01-01T00:00:00.0Z"]))
    >>> s.emt.stamp(3).tolist()
    ['2026@346.534', '2026@368.000']
    >>> s.emt.week_year.tolist(), s.emt.day.tolist()
    ([2026, 2026], [346, 368])
    >>> s.emt.words().tolist(), s.emt.quarter_number.tolist()
    (['the 11th Thursday of Q4 2026', 'leap Friday 2026'], [4, <NA>])
    >>> pd.Series(["2026@346.534"]).emt.parse()[0]
    Timestamp('2026-12-10 12:48:57.600000+0000', tz='UTC')

Time-zone-aware data is converted through the instant; **naive data is taken as UTC**.
Missing values (``NaT``) come out as ``<NA>`` / ``None``. All arithmetic is int64, never float.
"""
from __future__ import annotations

from typing import Any, Tuple

import numpy as np
import pandas as pd

from . import _core as c
from . import numpy as _np
from ._instant import EMT

__all__ = [
    "from_timestamp", "to_timestamp", "fields", "stamps", "parse", "from_fields", "EMTAccessor",
]


# ---------- scalars ----------

def from_timestamp(ts: Any) -> EMT:
    """``pandas.Timestamp`` -> :class:`EMT`, exactly (nanoseconds are kept). Naive = UTC."""
    if ts is pd.NaT:
        raise ValueError("NaT is not an instant")
    ts = pd.Timestamp(ts)
    try:
        return EMT(int(ts.value))  # always nanoseconds, whatever the Timestamp's unit
    except (OverflowError, ValueError):
        # a coarser-unit Timestamp beyond the nanosecond range: it carries no nanoseconds to lose
        return EMT.from_datetime(ts.to_pydatetime())


def to_timestamp(t: EMT) -> "pd.Timestamp":
    """:class:`EMT` -> UTC ``pandas.Timestamp`` with nanosecond precision.

    ``OverflowError`` outside the 64-bit nanosecond range (1677-09-21 to 2262-04-11)."""
    if not -(2**63) < t.unix_ns < 2**63:
        raise OverflowError(f"{t.stamp()} does not fit in a nanosecond Timestamp")
    return pd.Timestamp(t.unix_ns, unit="ns", tz="UTC")


# ---------- vectorised ----------

def _unwrap(obj: Any) -> Tuple[Any, Any, Any]:
    """Series / Index / array-like of datetimes -> (datetime64 ndarray in UTC, index, name)."""
    index = name = None
    if isinstance(obj, pd.Series):
        index, name = obj.index, obj.name
        if not isinstance(obj.dtype, pd.DatetimeTZDtype) and obj.dtype.kind != "M":
            obj = pd.to_datetime(obj, utc=True)
        values = obj.dt.tz_convert(None) if isinstance(obj.dtype, pd.DatetimeTZDtype) else obj
        return values.to_numpy(), index, name
    if not isinstance(obj, pd.DatetimeIndex):
        if isinstance(obj, np.ndarray) and obj.dtype.kind == "M":
            return obj, None, None
        obj = pd.DatetimeIndex(pd.to_datetime(obj, utc=True))
    name = obj.name
    values = obj.tz_convert(None) if obj.tz is not None else obj
    return values.to_numpy(), None, name


def _wrap(values: Any, mask: Any, index: Any, name: Any, as_index: bool, kind: str) -> Any:
    if mask is not None:
        if kind == "str":
            values = values.astype(object)
            values[mask] = None
        elif kind == "bool":
            values = pd.array(values, dtype="boolean")
            values[mask] = pd.NA
        else:
            values = pd.array(values, dtype="Int64")
            values[mask] = pd.NA
    if as_index:
        return pd.Index(values, name=name)
    return pd.Series(values, index=index, name=name)


class EMTAccessor:
    """``series.emt`` / ``index.emt``: Earth Metric Time fields and written forms, vectorised.

    On datetime data: ``week_year``, ``day``, ``ns_of_day``, ``weekday``, ``week``, ``quarter``,
    ``leap_week``, ``long_year``, ``mjd_day``, ``fields()`` (0-based, for arithmetic);
    ``iso_week``, ``iso_weekday``, ``quarter_number``, ``week_of_quarter``, ``moon``,
    ``day_of_moon``, ``weekday_name``,
    ``words()`` (1-based labels and dates in words, for display); ``stamp()``, ``date()``,
    ``restricted()``, ``url()``, ``short()``, ``time()``, ``clock()``, ``mjd()``.
    On string data: ``parse()``. There is deliberately no ``.emt.year``.
    """

    def __init__(self, obj: Any) -> None:
        self._obj = obj
        self._as_index = isinstance(obj, pd.Index)
        self._k: Any = None

    def _cal(self) -> Tuple[Any, Any, Any]:
        if self._k is None:
            values, index, name = _unwrap(self._obj)
            self._k = (_np._Cal(values), index, name)
        return self._k  # type: ignore[no-any-return]

    def _field(self, attr: str, kind: str = "int") -> Any:
        k, index, name = self._cal()
        return _wrap(getattr(k, attr), k.mask, index, name, self._as_index, kind)

    def _text(self, method: str, *args: Any) -> Any:
        k, index, name = self._cal()
        return _wrap(getattr(k, method)(*args), k.mask, index, name, self._as_index, "str")

    @property
    def week_year(self) -> Any:
        """The ISO week-numbering year. NOT the Gregorian year around New Year."""
        return self._field("week_year")

    @property
    def day(self) -> Any:
        """Day of the week-year, from 0."""
        return self._field("day")

    @property
    def ns_of_day(self) -> Any:
        return self._field("ns_of_day")

    @property
    def weekday(self) -> Any:
        """0 = Monday ... 6 = Sunday."""
        return self._field("weekday")

    @property
    def week(self) -> Any:
        return self._field("week")

    @property
    def quarter(self) -> Any:
        """0-3, or 4 for the leap week."""
        return self._field("quarter")

    @property
    def leap_week(self) -> Any:
        return self._field("leap_week", "bool")

    @property
    def long_year(self) -> Any:
        return self._field("long_year", "bool")

    @property
    def mjd_day(self) -> Any:
        return self._field("mjd_day")

    # ----- 1-based display labels (SPEC section 3a) -----

    def _label(self, values: Any, leap_is_missing: bool = False) -> Any:
        k, index, name = self._cal()
        mask = k.mask
        if leap_is_missing:
            mask = k.leap_week if mask is None else (mask | k.leap_week)  # always nullable Int64
        return _wrap(values, mask, index, name, self._as_index, "int")

    @property
    def iso_week(self) -> Any:
        """ISO week number, 1-53 (for display; ``week`` counts from 0)."""
        return self._label(self._cal()[0].week + 1)

    @property
    def iso_weekday(self) -> Any:
        """1 = Monday ... 7 = Sunday (for display; ``weekday`` counts from 0)."""
        return self._label(self._cal()[0].weekday + 1)

    @property
    def quarter_number(self) -> Any:
        """1-4 for display; ``<NA>`` in the leap week (nullable ``Int64``)."""
        return self._label(np.minimum(self._cal()[0].quarter, 3) + 1, leap_is_missing=True)

    @property
    def week_of_quarter(self) -> Any:
        """1-13; ``<NA>`` in the leap week (nullable ``Int64``)."""
        return self._label(np.minimum(self._cal()[0].day % 91 // 7, 12) + 1, leap_is_missing=True)

    @property
    def moon(self) -> Any:
        """Four-week moon, 1-13 (draft 7); ``<NA>`` in the leap week (nullable ``Int64``)."""
        return self._label(np.minimum(self._cal()[0].day // 28, 12) + 1, leap_is_missing=True)

    @property
    def day_of_moon(self) -> Any:
        """Day of the moon, 1-28; ``<NA>`` in the leap week (nullable ``Int64``)."""
        return self._label(self._cal()[0].day % 28 + 1, leap_is_missing=True)

    @property
    def weekday_name(self) -> Any:
        """``'Monday'`` ... ``'Sunday'``."""
        k, index, name = self._cal()
        names = np.array(c.WEEKDAY_NAMES, dtype=object)[k.weekday]
        return _wrap(names, k.mask, index, name, self._as_index, "str")

    def words(self, style: str = "quarter") -> Any:
        """Each date written out in English (``'the 11th Thursday of Q4 2026'``); ``style`` as for
        :meth:`EMT.words`. One string per distinct day, so long columns of few days are fast."""
        if style not in c.WORD_STYLES:
            raise ValueError(f"style must be one of {', '.join(c.WORD_STYLES)}")
        k, index, name = self._cal()
        wy, day = k.week_year.astype(np.int64), k.day.astype(np.int64)
        pairs, inverse = np.unique(np.stack([wy.ravel(), day.ravel()], axis=1), axis=0, return_inverse=True)
        texts = np.array([c.words(int(y), int(d), style) for y, d in pairs] or [""], dtype=object)
        out = texts[np.asarray(inverse).ravel()].reshape(wy.shape) if len(pairs) else np.array([], dtype=object)
        return _wrap(out, k.mask, index, name, self._as_index, "str")

    def fields(self) -> "pd.DataFrame":
        """All nine fields as a DataFrame aligned with the input."""
        k, index, _ = self._cal()
        cols = {}
        for col in ("week_year", "day", "ns_of_day", "weekday", "week", "quarter",
                    "leap_week", "long_year", "mjd_day"):
            kind = "bool" if col in ("leap_week", "long_year") else "int"
            cols[col] = _wrap(getattr(k, col), k.mask, index, None, False, kind)
        return pd.DataFrame(cols, index=index)

    def stamp(self, precision: int = 5) -> Any:
        """``'2026@346.53412'``: truncated, never rounded."""
        return self._text("stamp", precision, "@")

    def date(self) -> Any:
        """``'2026@346'``."""
        return self._text("stamp", 0, "@")

    def restricted(self, precision: int = 5) -> Any:
        """``'2026emt346.53412'``: where ``@`` is not allowed."""
        return self._text("stamp", precision, "emt")

    def url(self, precision: int = 5) -> Any:
        """``'2026%40346.53412'``."""
        return self._text("stamp", precision, "%40")

    def short(self, precision: int = 3) -> Any:
        """``'@346.534'``: display only."""
        return self._text("short", precision)

    def time(self, precision: int = 3) -> Any:
        """``'534emt'``."""
        return self._text("time", precision)

    def clock(self, precision: int = 3) -> Any:
        """``'.534'``: display only."""
        return self._text("clock", precision)

    def mjd(self, precision: int = 5) -> Any:
        """``'mjd61384.53412'``."""
        return self._text("mjd", precision)

    def parse(self, errors: str = "raise") -> Any:
        """Strings (stamps, restricted forms, day counts) -> UTC ``datetime64[ns]``.

        Missing values stay missing; ``errors="coerce"`` turns invalid strings into ``NaT``."""
        return parse(self._obj, errors=errors)


def fields(obj: Any) -> "pd.DataFrame":
    """All EMT fields of a datetime Series / DatetimeIndex / array as a DataFrame."""
    return EMTAccessor(obj).fields()


def stamps(obj: Any, precision: int = 5) -> Any:
    """EMT stamps for a datetime Series (-> Series) or DatetimeIndex / array (-> Index)."""
    return EMTAccessor(obj if isinstance(obj, (pd.Series, pd.Index)) else pd.DatetimeIndex(obj)).stamp(precision)


def parse(obj: Any, errors: str = "raise") -> Any:
    """Series / Index / list of EMT strings -> UTC datetimes (``datetime64[ns, UTC]``).

    The result is the earliest nanosecond of the interval each string names. Instants outside the 64-bit
    nanosecond range (1677-2262) raise ``OverflowError`` (or become ``NaT`` with
    ``errors="coerce"``)."""
    is_series = isinstance(obj, pd.Series)
    src = obj if isinstance(obj, (pd.Series, pd.Index)) else pd.Index(obj, dtype=object)
    raw = src.to_numpy(dtype=object, na_value=None)
    missing = np.array([v is None for v in raw], dtype=bool)
    if missing.any():
        out = np.full(raw.shape, np.datetime64("NaT", "ns"))
        out[~missing] = _np.parse(raw[~missing], errors=errors)
    else:
        out = _np.parse(raw, errors=errors)
    idx = pd.DatetimeIndex(out, name=getattr(src, "name", None)).tz_localize("UTC")
    return pd.Series(idx, index=obj.index, name=obj.name) if is_series else idx


def from_fields(week_year: Any, day: Any, ns_of_day: Any = 0) -> "pd.DatetimeIndex":
    """Columns of EMT fields -> a UTC ``DatetimeIndex`` (use ``.to_series()`` or assign directly)."""
    return pd.DatetimeIndex(_np.from_fields(week_year, day, ns_of_day)).tz_localize("UTC")


def _register() -> None:
    for register in (pd.api.extensions.register_series_accessor,
                     pd.api.extensions.register_index_accessor):
        register("emt")(EMTAccessor)


_register()
