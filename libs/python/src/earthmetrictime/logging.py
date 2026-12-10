"""Logging helpers that follow SPEC section 4.3: keep the ISO 8601 UTC timestamp, and carry
the EMT stamp as an *additional* field (e-mail-redacting log scrubbers delete bare stamps).

    import logging, earthmetrictime.logging as emt_logging
    handler = logging.StreamHandler()
    handler.addFilter(emt_logging.EMTFilter())
    handler.setFormatter(logging.Formatter("%(utc)s emt=%(emt)s %(levelname)s %(message)s"))
"""
from __future__ import annotations

import logging as _logging

from ._instant import EMT

__all__ = ["EMTFilter", "record_instant"]


def record_instant(record: "_logging.LogRecord") -> EMT:
    """The instant of a log record, to the nearest microsecond.

    ``LogRecord.created`` is a float of seconds (the one place the standard library forces a
    float on us); at today's dates it resolves about 0.24 microseconds, so the nearest
    microsecond recovers what the clock said. The float never reaches EMT arithmetic."""
    return EMT(round(record.created * 1_000_000) * 1_000)


class EMTFilter(_logging.Filter):
    """Adds ``record.emt`` (stamp) and ``record.utc`` (ISO 8601 UTC) to every record."""

    def __init__(self, precision: int = 5, iso_precision: int = 3) -> None:
        super().__init__()
        self.precision = precision
        self.iso_precision = iso_precision

    def filter(self, record: "_logging.LogRecord") -> bool:
        t = record_instant(record)
        record.emt = t.stamp(self.precision)
        record.utc = t.to_iso(self.iso_precision)
        return True
