"""Pendulum adapter (https://pendulum.eustace.io). Goes through the instant.

    >>> import pendulum
    >>> from earthmetrictime.pendulum import from_pendulum, to_pendulum
    >>> from_pendulum(pendulum.datetime(2027, 1, 1, tz="Asia/Tokyo")).stamp(3)
    '2026@367.625'
"""
from __future__ import annotations

from typing import Any

import pendulum as _pendulum

from ._instant import EMT, Duration

__all__ = ["from_pendulum", "to_pendulum", "from_pendulum_duration"]


def from_pendulum(value: Any) -> EMT:
    """``pendulum.DateTime`` -> :class:`EMT` (exact; Pendulum has microsecond resolution)."""
    if not isinstance(value, _pendulum.DateTime):
        raise TypeError("from_pendulum() needs a pendulum.DateTime")
    return EMT.from_datetime(value)


def to_pendulum(t: EMT) -> "_pendulum.DateTime":
    """:class:`EMT` -> UTC ``pendulum.DateTime``, truncated to the microsecond."""
    return _pendulum.instance(t.to_datetime())


def from_pendulum_duration(value: Any) -> Duration:
    """A ``pendulum.Duration`` without years or months -> :class:`Duration`.

    EMT has no year-length or month-length unit, so durations carrying either are refused."""
    if getattr(value, "years", 0) or getattr(value, "months", 0):
        raise ValueError("EMT durations have no year or month unit")
    return Duration.from_timedelta(value)
