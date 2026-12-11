"""Earth Metric Time: one decimal clock and calendar for the whole Earth.

    >>> import earthmetrictime as emt
    >>> t = emt.EMT.from_iso("2026-12-10T12:48:57.6Z")
    >>> t.stamp(3)
    '2026@346.534'
    >>> t.time()
    '534emt'
    >>> emt.EMT.parse("2026@346.534").to_iso(1)
    '2026-12-10T12:48:57.6Z'
    >>> t.words(), t.words("display")
    ('the 11th Thursday of Q4 2026', 'Thursday · week 50 · Q4')

The core (this module) is standard-library only. Adapters live in optional submodules:
``earthmetrictime.numpy``, ``.pandas``, ``.arrow``, ``.pendulum``, ``.dateutil``, ``.logging``.

The year number of a stamp is the ISO 8601 week-numbering year and is always called
``week_year``; there is no attribute named ``year`` anywhere in this package.
"""
from ._core import (
    MAX_FRACTION_DIGITS,
    MJD_UNIX_EPOCH,
    NS_PER_CENTIDAY,
    NS_PER_DAY,
    NS_PER_DECIDAY,
    NS_PER_MICRODAY,
    NS_PER_MILLIDAY,
    SEASON_NAMES,
    UNITS,
    WEEKDAY_NAMES,
    WORD_STYLES,
    Fields,
    Labels,
    ParseError,
    format_clock,
    format_date,
    auto_unit,
    duration_words,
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
    labels,
    next_quarterly,
    nth_weekday_of_quarter,
    nth_weekday_of_year,
    ordinal,
    parse,
    parse_duration,
    parse_duration_words,
    parse_iso,
    parse_time,
    parse_url,
    parse_words,
    plus_years,
    spoken,
    to_unix_ns,
    words,
    year_length,
    year_start,
)
from ._instant import (
    CENTIDAY, DAY, DECIDAY, EMT, MICRODAY, MILLIDAY, WEEK, Duration, now, parse_datetime,
)

__version__ = "0.1.0"
SPEC_VERSION = "1.0-draft7"

# Show the public path in tracebacks and reprs, not the private module.
for _cls in (EMT, Duration, Fields, Labels, ParseError):
    _cls.__module__ = __name__
del _cls

__all__ = [
    "EMT", "Duration", "Fields", "Labels", "ParseError", "now",
    "DAY", "DECIDAY", "CENTIDAY", "MILLIDAY", "MICRODAY", "WEEK", "UNITS",
    "NS_PER_DAY", "NS_PER_DECIDAY", "NS_PER_CENTIDAY", "NS_PER_MILLIDAY", "NS_PER_MICRODAY", "MJD_UNIX_EPOCH", "MAX_FRACTION_DIGITS",
    "WEEKDAY_NAMES", "SEASON_NAMES", "WORD_STYLES", "SPEC_VERSION",
    "from_unix_ns", "to_unix_ns", "year_start", "year_length", "is_long_year", "plus_years",
    "format_stamp", "format_date", "format_restricted", "format_url", "format_short",
    "format_time", "format_clock", "format_mjd", "format_duration", "format_iso",
    "parse", "parse_url", "parse_time", "parse_iso", "parse_duration", "parse_datetime", "is_stamp", "spoken",
    "labels", "ordinal", "words", "parse_words",
    "nth_weekday_of_quarter", "nth_weekday_of_year", "next_quarterly",
    "duration_words", "parse_duration_words", "auto_unit",
]
