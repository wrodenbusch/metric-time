"""dateutil adapter: turn anything ``dateutil.parser`` understands into an :class:`EMT`.

    >>> from earthmetrictime.dateutil import parse
    >>> parse("10 Dec 2026 12:48:57.6 UTC").stamp(3)
    '2026@346.534'
    >>> parse("2026-12-31 19:00 -05:00").stamp(3)     # an offset is honoured
    '2026@368.000'

A text with no zone or offset is taken as **UTC**, never as local time. EMT strings themselves
go to ``EMT.parse``; this module is for everything else.
"""
from __future__ import annotations

import datetime as _dt
from typing import Any

from dateutil import parser as _parser
from dateutil import tz as _tz

from ._instant import EMT

__all__ = ["parse", "from_rrule"]


def parse(text: str, **kwargs: Any) -> EMT:
    """``dateutil.parser.parse(text, **kwargs)`` -> :class:`EMT`. Naive results are UTC.

    Missing date parts default to 1970-01-01 rather than to today, so the result never depends
    on when or where the code runs (override with ``default=``)."""
    kwargs.setdefault("default", _dt.datetime(1970, 1, 1))
    dt = _parser.parse(text, **kwargs)
    if dt.tzinfo is not None and dt.utcoffset() is None:
        dt = dt.replace(tzinfo=_tz.UTC)
    return EMT.from_datetime(dt)


def from_rrule(rule: Any, limit: int = 1000) -> "list[EMT]":
    """The first ``limit`` occurrences of a ``dateutil.rrule`` as :class:`EMT` instants."""
    out = []
    for i, dt in enumerate(rule):
        if i >= limit:
            break
        out.append(EMT.from_datetime(dt))
    return out
