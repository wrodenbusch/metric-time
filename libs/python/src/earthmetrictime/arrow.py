"""Arrow adapter (https://arrow.readthedocs.io). Goes through the instant.

    >>> import arrow
    >>> from earthmetrictime.arrow import from_arrow, to_arrow
    >>> from_arrow(arrow.get("2026-12-10T12:48:57.6+00:00")).stamp(3)
    '2026@346.534'
"""
from __future__ import annotations

from typing import Any

import arrow as _arrow

from ._instant import EMT

__all__ = ["from_arrow", "to_arrow", "now"]


def from_arrow(value: Any) -> EMT:
    """``arrow.Arrow`` -> :class:`EMT` (exact; Arrow has microsecond resolution)."""
    if not isinstance(value, _arrow.Arrow):
        raise TypeError("from_arrow() needs an arrow.Arrow")
    return EMT.from_datetime(value.datetime)


def to_arrow(t: EMT) -> "_arrow.Arrow":
    """:class:`EMT` -> UTC ``arrow.Arrow``, truncated to the microsecond."""
    return _arrow.Arrow.fromdatetime(t.to_datetime())


def now() -> EMT:
    """``arrow.utcnow()`` as an :class:`EMT` (prefer ``earthmetrictime.now()``: nanoseconds)."""
    return from_arrow(_arrow.utcnow())
