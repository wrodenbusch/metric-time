"""SQLAlchemy column types that give you :class:`~earthmetrictime.EMT` values.

    from earthmetrictime.sqlalchemy import EMTDateTime, EMTNanoseconds

    class Event(Base):
        __tablename__ = "event"
        id: Mapped[int] = mapped_column(primary_key=True)
        seen: Mapped[EMT] = mapped_column(EMTDateTime)       # TIMESTAMP WITH TIME ZONE, microseconds
        exact: Mapped[EMT] = mapped_column(EMTNanoseconds)   # BIGINT unix_ns, lossless 1677-2262

Both store ordinary, portable values that every other tool can read (a UTC timestamp, or an
integer), never the stamp text: conversions go through the instant. Comparisons in queries
work with EMT values on either side: ``select(Event).where(Event.seen >= EMT.parse("2026@346"))``.
"""
from __future__ import annotations

import datetime as _dt
from typing import Any, Optional

from sqlalchemy import BigInteger, DateTime
from sqlalchemy.types import TypeDecorator

from ._instant import EMT

__all__ = ["EMTDateTime", "EMTNanoseconds"]

_UTC = _dt.timezone.utc


def _coerce(value: Any) -> EMT:
    return value if isinstance(value, EMT) else EMT.from_any(value)


class EMTDateTime(TypeDecorator):  # type: ignore[type-arg]
    """Stored as a time-zone-aware timestamp in UTC (microsecond resolution: sub-microsecond
    digits are floored on the way in). Returned as :class:`EMT`. Accepts EMT, ``datetime``
    (naive = UTC), ``date`` and EMT / ISO 8601 text when binding."""

    impl = DateTime(timezone=True)
    cache_ok = True

    def process_bind_param(self, value: Any, dialect: Any) -> Optional[_dt.datetime]:
        if value is None:
            return None
        return _coerce(value).to_datetime()

    def process_result_value(self, value: Any, dialect: Any) -> Optional[EMT]:
        if value is None:
            return None
        return EMT.from_datetime(value)  # drivers without zone support return naive UTC

    def process_literal_param(self, value: Any, dialect: Any) -> str:
        return "NULL" if value is None else "'" + _coerce(value).to_datetime().isoformat(sep=" ") + "'"

    @property
    def python_type(self) -> type:
        return EMT


class EMTNanoseconds(TypeDecorator):  # type: ignore[type-arg]
    """Stored as a 64-bit integer of nanoseconds since the Unix epoch: lossless, sortable and
    index-friendly. ``OverflowError`` outside the 64-bit range (1677-09-21 to 2262-04-11)."""

    impl = BigInteger
    cache_ok = True

    def process_bind_param(self, value: Any, dialect: Any) -> Optional[int]:
        if value is None:
            return None
        ns = _coerce(value).unix_ns
        if not -(2**63) <= ns < 2**63:
            raise OverflowError("instant does not fit in a 64-bit nanosecond column")
        return ns

    def process_result_value(self, value: Any, dialect: Any) -> Optional[EMT]:
        return None if value is None else EMT(int(value))

    def process_literal_param(self, value: Any, dialect: Any) -> str:
        return "NULL" if value is None else str(self.process_bind_param(value, dialect))

    @property
    def python_type(self) -> type:
        return EMT
