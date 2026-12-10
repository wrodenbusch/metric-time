"""Earth Metric Time: one decimal clock and calendar for the whole Earth.

    >>> import earthmetrictime as emt
    >>> t = emt.EMT.from_iso("2026-12-10T12:48:57.6Z")
    >>> t.stamp(3)
    '2026@346.534'
    >>> t.time()
    '534emt'
    >>> emt.EMT.parse("2026@346.534").to_iso(1)
    '2026-12-10T12:48:57.6Z'

The core (this module) is standard-library only. Adapters live in optional submodules:
``earthmetrictime.numpy``, ``.pandas``, ``.arrow``, ``.pendulum``, ``.dateutil``, ``.logging``.

The year number of a stamp is the ISO 8601 week-numbering year and is always called
``week_year``; there is no attribute named ``year`` anywhere in this package.
"""
from ._core import (
    MAX_FRACTION_DIGITS,
    MJD_UNIX_EPOCH,
    NS_PER_DAY,
    NS_PER_MICRODAY,
    NS_PER_MILLIDAY,
    WEEKDAY_NAMES,
    Fields,
    ParseError,
    format_clock,
    format_date,
    format_duration,
    format_iso,
    format_mjd,
    format_restricted,
    format_short,
    format_stamp,
    format_time,
    format_url,
    from_unix_ns,
    is_long_year,
    is_stamp,
    parse,
    parse_duration,
    parse_iso,
    parse_time,
    parse_url,
    plus_years,
    spoken,
    to_unix_ns,
    year_length,
    year_start,
)
from ._instant import DAY, EMT, MICRODAY, MILLIDAY, WEEK, Duration, now, parse_datetime

__version__ = "0.1.0"
SPEC_VERSION = "1.0-draft5"

__all__ = [
    "EMT", "Duration", "Fields", "ParseError", "now",
    "DAY", "WEEK", "MILLIDAY", "MICRODAY",
    "NS_PER_DAY", "NS_PER_MILLIDAY", "NS_PER_MICRODAY", "MJD_UNIX_EPOCH", "MAX_FRACTION_DIGITS",
    "WEEKDAY_NAMES", "SPEC_VERSION",
    "from_unix_ns", "to_unix_ns", "year_start", "year_length", "is_long_year", "plus_years",
    "format_stamp", "format_date", "format_restricted", "format_url", "format_short",
    "format_time", "format_clock", "format_mjd", "format_duration", "format_iso",
    "parse", "parse_url", "parse_time", "parse_iso", "parse_duration", "parse_datetime", "is_stamp", "spoken",
]
