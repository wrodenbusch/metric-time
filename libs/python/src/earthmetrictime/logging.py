"""Logging helpers that follow SPEC section 4.3: keep the ISO 8601 UTC timestamp, and carry
the EMT stamp as an *additional* field (e-mail-redacting log scrubbers delete bare stamps).

    import logging, earthmetrictime.logging as emt_logging
    handler = logging.StreamHandler()
    handler.addFilter(emt_logging.EMTFilter())
    handler.setFormatter(logging.Formatter("%(utc)s emt=%(emt)s %(levelname)s %(message)s"))
"""
from __future__ import annotations

import json as _json
import logging as _logging
from typing import Any, Optional

from ._instant import EMT

__all__ = ["EMTFilter", "EMTFormatter", "EMTJsonFormatter", "record_instant"]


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


class EMTFormatter(_logging.Formatter):
    """A ``logging.Formatter`` whose timestamp stays ISO 8601 UTC and which adds the EMT stamp
    as its own field, ``%(emt)s``.

        handler.setFormatter(EMTFormatter())
        # 2026-12-10T12:48:57.600Z emt=2026@346.53400 INFO app started

    ``%(asctime)s`` is ISO 8601 UTC with ``iso_precision`` fraction digits (never local time);
    ``%(emt)s`` is the stamp with ``precision`` digits. Pass your own ``fmt`` to rearrange.
    """

    default_format = "%(asctime)s emt=%(emt)s %(levelname)s %(name)s %(message)s"

    def __init__(self, fmt: Optional[str] = None, precision: int = 5, iso_precision: int = 3,
                 **kwargs: Any) -> None:
        super().__init__(fmt or self.default_format, **kwargs)
        self.precision = precision
        self.iso_precision = iso_precision

    def formatTime(self, record: "_logging.LogRecord", datefmt: Optional[str] = None) -> str:
        return record_instant(record).to_iso(self.iso_precision)

    def format(self, record: "_logging.LogRecord") -> str:
        record.emt = record_instant(record).stamp(self.precision)
        return super().format(record)


class EMTJsonFormatter(_logging.Formatter):
    """One JSON object per line: ``time`` (ISO 8601 UTC, the primary timestamp), ``emt`` (the
    stamp, an additional field), ``level``, ``logger``, ``message``, plus ``exception`` when
    there is one and any ``extra`` keys named in ``fields``."""

    def __init__(self, precision: int = 5, iso_precision: int = 6, fields: Any = ()) -> None:
        super().__init__()
        self.precision = precision
        self.iso_precision = iso_precision
        self.fields = tuple(fields)

    def format(self, record: "_logging.LogRecord") -> str:
        t = record_instant(record)
        out = {
            "time": t.to_iso(self.iso_precision), "emt": t.stamp(self.precision),
            "level": record.levelname, "logger": record.name, "message": record.getMessage(),
        }
        if record.exc_info:
            out["exception"] = self.formatException(record.exc_info)
        for name in self.fields:
            if hasattr(record, name):
                out[name] = getattr(record, name)
        return _json.dumps(out, default=str, ensure_ascii=False)
