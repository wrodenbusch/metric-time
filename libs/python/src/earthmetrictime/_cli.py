"""Command line: ``python -m earthmetrictime`` / ``emt-py``.

    emt-py                          the time now
    emt-py now -p 5 --form all
    emt-py convert 2026@346.534     EMT -> ISO 8601 UTC
    emt-py convert 2026-12-10T12:48:57.6Z     ISO 8601 -> EMT
    emt-py explain 2026@346.534
    emt-py explain "the 11th Thursday of Q4 2026"

This tool only reads the clock. It never sets it.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from typing import List, Optional, Sequence, Tuple

from . import _core as c
from ._instant import EMT

_FORMS = ("stamp", "date", "time", "clock", "short", "mjd", "restricted", "url", "iso")
_UNIX = re.compile(r"\Aunix:(-?)([0-9]+)(?:\.([0-9]{1,9}))?\Z")
_FRAC = re.compile(r"\.([0-9]+)\Z")


def _form(t: EMT, form: str, precision: Optional[int]) -> str:
    if form == "date":
        return t.date()
    if form == "iso":
        return _iso(t, precision)
    method = getattr(t, form)
    if precision is None:
        return str(method())
    if form == "time":
        precision = max(precision, 3)
    if form == "clock":
        precision = max(precision, 1)
    return str(method(precision))


def _all_forms(t: EMT, precision: Optional[int]) -> "dict[str, str]":
    return {f: _form(t, f, precision) for f in _FORMS}


def _read(text: str) -> Tuple[str, EMT, Optional[int]]:
    """-> (kind, instant, fraction digits given). kind is 'emt', 'iso' or 'unix'."""
    try:
        ns = c.parse_url(text)
        m = _FRAC.search(text)
        return "emt", EMT(ns), len(m.group(1)) if m else 0
    except ValueError:
        pass
    try:
        return "emt", EMT.parse_words(text), 0  # "the 11th Thursday of Q4 2026": the whole day
    except ValueError:
        pass
    m = _UNIX.match(text)
    if m:
        sign, whole, frac = m.groups()
        ns = int(whole) * 1_000_000_000 + int((frac or "").ljust(9, "0") or 0)
        return "unix", EMT(-ns if sign else ns), None
    try:
        return "iso", EMT(c.parse_iso(text)), None
    except ValueError:
        raise ValueError(
            f"cannot read {text!r}: expected an EMT stamp (2026@346.534), a day count "
            "(mjd61384.534), a date in words (the 11th Thursday of Q4 2026), ISO 8601 "
            "(2026-12-10T12:48:57Z) or unix:SECONDS") from None


def _iso(t: EMT, precision: Optional[int] = None) -> str:
    """ISO 8601 UTC with exactly the digits needed (or a fixed number when asked)."""
    if precision is not None:
        return t.to_iso(min(precision, 9))
    text = t.to_iso(9)[:-1].rstrip("0")
    return (text[:-1] if text.endswith(".") else text) + "Z"


def _hms(ns_of_day: int) -> str:
    secs, sub = divmod(ns_of_day, 1_000_000_000)
    out = f"{secs // 3600:02d}:{secs // 60 % 60:02d}:{secs % 60:02d}"
    frac = str(sub).zfill(9).rstrip("0")
    return out + ("." + frac if frac else "")


def _cmd_now(args: argparse.Namespace) -> int:
    t = EMT.now()
    if args.json:
        print(json.dumps({"unix_ns": str(t.unix_ns), **t.as_dict(), **t.labels._asdict(),
                          "words": t.words(), "display": t.words("display"),
                          **_all_forms(t, args.precision)}, ensure_ascii=False))
    elif args.form == "all":
        for name, text in _all_forms(t, args.precision).items():
            print(f"{name:<11}{text}")
    else:
        print(_form(t, args.form, args.precision))
    return 0


def _convert_one(text: str, precision: Optional[int]) -> str:
    try:
        ns_of_day = c.parse_time(text)
    except ValueError:
        pass
    else:
        return _hms(ns_of_day) + " UTC"
    kind, t, _ = _read(text)
    if kind == "emt":
        return _iso(t, precision)
    return t.stamp(5 if precision is None else precision)


def _cmd_convert(args: argparse.Namespace) -> int:
    status = 0
    for text in args.values:
        try:
            print(_convert_one(text, args.precision))
        except ValueError as e:
            print(f"emt-py: {e}", file=sys.stderr)
            status = 2
    return status


def explain(text: str) -> str:
    """A plain-English breakdown of a stamp, day count, time alone or ISO 8601 instant."""
    try:
        ns_of_day = c.parse_time(text)
    except ValueError:
        pass
    else:
        given = len(re.sub(r"[^0-9]", "", text))
        width = c.NS_PER_DAY // 10**given
        return "\n".join([
            text,
            "  a time alone: no date, the same everywhere on Earth",
            f"  millidays   {ns_of_day // c.NS_PER_MILLIDAY} of 1000 "
            f"({c.format_duration(ns_of_day, 'd', max(given, 3))} into the UTC day)",
            f"  UTC         {_hms(ns_of_day)} <= t < {_hms(min(ns_of_day + width, c.NS_PER_DAY - 1))}"
            if ns_of_day + width < c.NS_PER_DAY else f"  UTC         from {_hms(ns_of_day)} to the end of the day",
        ])
    kind, t, digits = _read(text)
    f = t.fields
    lines: List[str] = [text]
    y, m, d = c.civil_from_days(t.unix_day)
    lines.append(f"  week-year   {f.week_year}  ({t.year_length} days: {'long, has a leap week' if f.long_year else 'short'})")
    lines.append(f"  day         {f.day}  (days count from 0; last day is {t.year_length - 1})")
    lines.append(f"  weekday     {t.weekday_name}  (ISO weekday {t.iso_weekday}; field weekday = {f.weekday}, from 0)")
    if f.leap_week:
        lines.append(f"  week        {t.iso_week} · the leap week, in no quarter  (fields week = {f.week}, quarter = 4)")
    else:
        lines.append(f"  week        {t.iso_week} · Q{t.quarter_number}, week {t.week_of_quarter} of the quarter  "
                     f"(fields week = {f.week}, quarter = {f.quarter}, from 0)")
    lines.append(f"  in words    {t.words()}  /  {t.words('year')}")
    lines.append("  moon        " + ("none: the leap week belongs to no moon" if f.leap_week
                                     else f"{t.moon}, day {t.day_of_moon}  ({t.words('moon')})"))
    lines.append(f"  said        {t.spoken()}")
    lines.append(f"  time        {t.time(max(digits or 3, 3))}  ({c.format_duration(f.ns_of_day, 'd', max(digits or 5, 3))} of the UTC day elapsed)")
    if kind == "emt":
        width = c.NS_PER_DAY // 10**(digits or 0)
        unit = {0: "the whole day", 3: "one milliday, 86.4 s", 5: "0.864 s"}.get(digits or 0, f"1e-{digits} day")
        lines.append(f"  names       {_iso(t)} <= t < {_iso(EMT(t.unix_ns + width))}  ({unit})")
    else:
        lines.append(f"  stamp       {t.stamp(5)}   (to 9 digits: {t.stamp(9)})")
    lines.append(f"  UTC         {_iso(t)}")
    lines.append(f"  day count   {t.mjd(digits if digits is not None else 5)}")
    lines.append(f"  unix_ns     {t.unix_ns}")
    shown = digits if digits is not None else 5
    lines.append(f"  other forms {t.restricted(shown)}   {t.url(shown)}   {t.short(shown)} (display only)")
    if y != f.week_year:
        lines.append(f"  NOTE        the Gregorian year here is {y}, the week-year is {f.week_year}: "
                     "never copy the year number between calendars")
    return "\n".join(lines)


def _cmd_explain(args: argparse.Namespace) -> int:
    try:
        print(explain(args.value))
    except ValueError as e:
        print(f"emt-py: {e}", file=sys.stderr)
        return 2
    return 0


def _precision(text: str) -> int:
    n = int(text)
    if not 0 <= n <= c.MAX_FRACTION_DIGITS:
        raise argparse.ArgumentTypeError("precision must be between 0 and 18")
    return n


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        prog="emt-py", description="Earth Metric Time: a decimal clock and calendar. "
        "Reads the clock; never sets it.")
    sub = parser.add_subparsers(dest="command")
    p_now = sub.add_parser("now", help="the current time (default)")
    p_now.add_argument("-p", "--precision", type=_precision, default=None, help="fraction digits")
    p_now.add_argument("--form", choices=_FORMS + ("all",), default="stamp")
    p_now.add_argument("--json", action="store_true", help="every field and form as one JSON object")
    p_now.set_defaults(func=_cmd_now)
    p_conv = sub.add_parser("convert", help="EMT -> ISO 8601 UTC, or ISO 8601 / unix:SECONDS -> EMT")
    p_conv.add_argument("values", nargs="+", metavar="VALUE")
    p_conv.add_argument("-p", "--precision", type=_precision, default=None,
                        help="fraction digits of the output")
    p_conv.set_defaults(func=_cmd_convert)
    p_exp = sub.add_parser("explain", help="break a stamp down field by field")
    p_exp.add_argument("value", metavar="VALUE")
    p_exp.set_defaults(func=_cmd_explain)
    args = parser.parse_args(list(sys.argv[1:] if argv is None else argv) or ["now"])
    if not hasattr(args, "func"):
        parser.print_help()
        return 2
    return int(args.func(args))
