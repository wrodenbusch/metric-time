"""Jinja2 filters.

    >>> import datetime as dt
    >>> from jinja2 import Environment
    >>> import earthmetrictime.jinja2 as emt_jinja2
    >>> env = emt_jinja2.install(Environment(autoescape=True))
    >>> when = dt.datetime(2026, 12, 10, 12, 48, 57, 600000, tzinfo=dt.timezone.utc)
    >>> env.from_string("{{ when|emt(3) }} / {{ when|emt_time }} / {{ when|emt_date }}").render(when=when)
    '2026@346.534 / 534emt / 2026@346'
    >>> env.from_string("{{ when|emt_words }} / {{ when|emt_words('display') }}").render(when=when)
    'the 11th Thursday of Q4 2026 / Thursday · week 50 · Q4'
    >>> from earthmetrictime import Duration
    >>> env.from_string("{{ when|emt_words('moon') }}; back in {{ d|emt_duration_words }}").render(
    ...     when=when, d=Duration.parse("2cd"))
    'moon 13, day 11, 2026; back in 2 centi'
    >>> env.from_string("{{ when|emt_html(3) }}").render(when=when)
    '<time datetime="2026-12-10T12:48:57.600Z">2026@346.534</time>'

Each filter accepts whatever ``EMT.from_any`` does: an ``EMT``, a ``datetime`` (naive = UTC), a
``date``, EMT or ISO 8601 text. ``emt_html`` wraps the stamp in ``<time>`` (SPEC section 4: show
stamps in code or time markup so that nothing auto-links them as an e-mail address).
"""
from __future__ import annotations

from typing import Any, Callable, Dict

from markupsafe import Markup

from ._instant import EMT, Duration

__all__ = ["install", "FILTERS", "emt", "emt_time", "emt_date", "emt_short", "emt_spoken", "emt_words",
           "emt_duration_words", "emt_html"]


def emt(value: Any, precision: int = 5) -> str:
    """``{{ when|emt }}`` -> ``2026@346.53412``; ``{{ when|emt(3) }}`` -> ``2026@346.534``."""
    return EMT.from_any(value).stamp(precision)


def emt_time(value: Any, precision: int = 3) -> str:
    """``{{ when|emt_time }}`` -> ``534emt``."""
    return EMT.from_any(value).time(precision)


def emt_date(value: Any) -> str:
    """``{{ when|emt_date }}`` -> ``2026@346``."""
    return EMT.from_any(value).date()


def emt_short(value: Any, precision: int = 3) -> str:
    """``{{ when|emt_short }}`` -> ``@346.534`` (display only)."""
    return EMT.from_any(value).short(precision)


def emt_spoken(value: Any) -> str:
    """``{{ when|emt_spoken }}`` -> ``five thirty-four E M T``."""
    return EMT.from_any(value).spoken()


def emt_words(value: Any, style: str = "quarter") -> str:
    """``{{ when|emt_words }}`` -> ``the 11th Thursday of Q4 2026``; ``{{ when|emt_words('display') }}``
    -> ``Thursday · week 50 · Q4``. Styles: quarter, season, year, week, moon, day, display."""
    return EMT.from_any(value).words(style)


def emt_duration_words(value: Any, unit: str = "auto", style: str = "short", precision: int = 0) -> str:
    """``{{ d|emt_duration_words }}`` -> ``2 centi``; ``{{ d|emt_duration_words('cd', 'formal', 2) }}``
    -> ``2.08 centidays``. Accepts a :class:`Duration`, a ``timedelta`` or duration text (``'2cd'``)."""
    return _duration(value).words(unit, style, precision)


def _duration(value: Any) -> Duration:
    if isinstance(value, Duration):
        return value
    if isinstance(value, str):
        return Duration.parse(value)
    return Duration.from_timedelta(value)


def emt_html(value: Any, precision: int = 5) -> Markup:
    """``<time datetime="2026-12-10T12:48:57.600Z">2026@346.534</time>``, already safe."""
    t = EMT.from_any(value)
    return Markup('<time datetime="%s">%s</time>') % (t.to_iso(3), t.stamp(precision))


FILTERS: Dict[str, Callable[..., Any]] = {
    "emt": emt, "emt_time": emt_time, "emt_date": emt_date, "emt_short": emt_short,
    "emt_spoken": emt_spoken, "emt_words": emt_words,
    "emt_duration_words": emt_duration_words, "emt_html": emt_html,
}


def install(environment: Any) -> Any:
    """Add the filters to a Jinja2 ``Environment`` (also works for Flask's ``app.jinja_env``)."""
    environment.filters.update(FILTERS)
    return environment
