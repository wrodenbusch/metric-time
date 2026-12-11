"""``{% load emt %}``: template filters.

    {{ event.seen|emt }}          2026@346.53412
    {{ event.seen|emt:3 }}        2026@346.534
    {{ event.seen|emt_time }}     534emt
    {{ event.seen|emt_date }}     2026@346
    {{ event.seen|emt_short }}    @346.534           (display only)
    {{ event.seen|emt_spoken }}   five thirty-four E M T
    {{ event.seen|emt_words }}    the 11th Thursday of Q4 2026
    {{ event.seen|emt_words:"display" }}   Thursday · week 50 · Q4
    {{ event.seen|emt_words:"moon" }}      moon 13, day 11, 2026
    {{ event.took|emt_duration_words }}    2 centi   (a Duration, timedelta or '2cd')
    {{ event.seen|emt_html:3 }}   <time datetime="2026-12-10T12:48:57.600Z">2026@346.534</time>

Each accepts an EMT, a datetime (aware, or naive = UTC), a date, or EMT / ISO 8601 text.
Like Django's own ``date`` filter, a value that cannot be read renders as an empty string.
"""
from __future__ import annotations

from typing import Any, Callable

from django import template
from django.utils.html import format_html

from ..._instant import EMT, Duration

register = template.Library()


def _safe(render: Callable[[EMT, int], Any], value: Any, precision: Any, default: int) -> Any:
    if value is None or value == "":
        return ""
    try:
        return render(EMT.from_any(value), default if precision is None else int(precision))
    except (ValueError, TypeError, OverflowError):
        return ""


@register.filter(name="emt")
def emt(value: Any, precision: Any = None) -> str:
    return _safe(lambda t, p: t.stamp(p), value, precision, 5)


@register.filter(name="emt_time")
def emt_time(value: Any, precision: Any = None) -> str:
    return _safe(lambda t, p: t.time(p), value, precision, 3)


@register.filter(name="emt_date")
def emt_date(value: Any) -> str:
    return _safe(lambda t, p: t.date(), value, None, 0)


@register.filter(name="emt_short")
def emt_short(value: Any, precision: Any = None) -> str:
    return _safe(lambda t, p: t.short(p), value, precision, 3)


@register.filter(name="emt_spoken")
def emt_spoken(value: Any) -> str:
    return _safe(lambda t, p: t.spoken(), value, None, 0)


@register.filter(name="emt_words")
def emt_words(value: Any, style: Any = None) -> str:
    """The date in words (SPEC 3a); style is quarter (default), season, year, week, day or display."""
    if value is None or value == "":
        return ""
    try:
        return EMT.from_any(value).words("quarter" if style is None else str(style))
    except (ValueError, TypeError, OverflowError):
        return ""


@register.filter(name="emt_duration_words")
def emt_duration_words(value: Any, style: Any = None) -> str:
    """A duration in words (SPEC 3b): ``2 centi``, or ``2 centidays`` with ``:"formal"``."""
    if value is None or value == "":
        return ""
    try:
        d = value if isinstance(value, Duration) else (
            Duration.parse(value) if isinstance(value, str) else Duration.from_timedelta(value))
        return d.words(style="short" if style is None else str(style))
    except (ValueError, TypeError, AttributeError):
        return ""


@register.filter(name="emt_html")
def emt_html(value: Any, precision: Any = None) -> Any:
    """The stamp inside ``<time>``, so nothing auto-links it as an e-mail address (SPEC 4.1)."""
    return _safe(lambda t, p: format_html('<time datetime="{}">{}</time>', t.to_iso(3), t.stamp(p)),
                 value, precision, 5)
