#!/usr/bin/env python3
"""Generates the Watch Face Format document for the Earth Metric Time face, and checks its arithmetic.

    python3 tools/gen_watchface.py            write src/main/res/raw/watchface.xml
    python3 tools/gen_watchface.py --check    evaluate the generated expressions against reference/emt_ref.py

Why a generator: the Watch Face Format has no variables, so every expression must be written out
in full, and the calendar ones nest (the day number contains the week-year arithmetic, which
contains the UTC day, which contains the UTC second of the day). Composing them here keeps one
definition of each quantity.

The format offers no UTC time-of-day source and (version 3) these relevant ones:
  [SECONDS_IN_DAY]               local seconds since local midnight, 0..86399
  [TIMEZONE_OFFSET_MINUTES_DST]  minutes to add to UTC to get local time, daylight saving included
  [HOURS_SINCE_EPOCH]            hours since 1970-01-01T00:00Z
The documentation does not say whether expressions are evaluated in 32-bit or 64-bit floating
point, so every intermediate value here stays below 2^24 (16 777 216), where both are exact for
integers: that rules out [UTC_TIMESTAMP] and [SECONDS_SINCE_EPOCH]. --check evaluates in both.

The calendar arithmetic uses the plain four-year leap cycle and is therefore valid for
2001-01-01 .. 2099-12-31 (the format's own [YEAR] source is clamped to 1902..2100 anyway).
"""
import math
import os
import re
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "src", "main", "res", "raw", "watchface.xml")

# ---------- the quantities, as Watch Face Format expressions ----------

# UTC seconds since UTC midnight, 0..86399.
U = "(([SECONDS_IN_DAY] - [TIMEZONE_OFFSET_MINUTES_DST] * 60 + 86400) % 86400)"
# Thousandths and hundredths of the day elapsed, truncated: 86.4 s = 864/10 s.
MILLIDAY = f"floor({U} * 10 / 864)"
CENTIDAY = f"floor({U} / 864)"
# Degrees round the ring (0 at the top, clockwise): 360 * U / 86400.
ANGLE = f"({U} / 240)"
# Whole days since 1970-01-01 (UTC). Subtracting the UTC hour of the day first makes this exact
# whether [HOURS_SINCE_EPOCH] is delivered as a whole number or with a fraction.
D = f"round(([HOURS_SINCE_EPOCH] - {U} / 3600) / 24)"
# Weekday, 0 = Monday (1970-01-01 was a Thursday).
WD = f"(({D} + 3) % 7)"
# The Thursday of this week, as days since Monday 2001-01-01 (unix day 11323).
N = f"({D} - {WD} + 3 - 11323)"
R = f"({N} % 1461)"                       # day within the four-year cycle
YOC = f"clamp(floor({R} / 365), 0, 3)"    # year within the cycle
WEEK_YEAR = f"round(2001 + 4 * floor({N} / 1461) + {YOC})"
DOY = f"({R} - 365 * {YOC})"              # the Thursday's day of its Gregorian year, from 0
WEEK = f"round(floor({DOY} / 7))"
DAY = f"round(7 * floor({DOY} / 7) + {WD})"
QUARTER = f"round(floor({DAY} / 91))"
# Display labels (SPEC §3a): weeks and quarters are shown counted from 1 (ISO week, Q1-Q4).
ISO_WEEK = f"round(floor({DOY} / 7) + 1)"
QUARTER_NUMBER = f"round(floor({DAY} / 91) + 1)"


def digit(expr, place):
    """One decimal digit of a non-negative integer expression (place 0 = units), as an integer."""
    return f"round(floor({expr} / {10 ** place}) % 10)" if place else f"round({expr} % 10)"


# ---------- the face ----------

# The dark-appearance tokens of apps/apple/DESIGN.md, on true black.
INK, MUTED, FAINT, HAIRLINE, ACCENT = "#FFF2EEE6", "#FFA3ACBD", "#FF7C879C", "#FF2A3550", "#FFFFB23E"
SIZE, C = 450, 225
RING_R = 205           # radius of the day ring
STROKE = 10
WEEKDAYS = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]


def params(*exprs):
    return "".join(f'<Parameter expression="{e}"/>' for e in exprs)


def text_part(y, height, size, body, extra="", weight="NORMAL"):
    return f"""
    <PartText x="0" y="{y}" width="{SIZE}" height="{height}"{extra}>
      <Text align="CENTER" ellipsis="FALSE">
        {body.replace("__SIZE__", str(size)).replace("__WEIGHT__", weight)}
      </Text>
    </PartText>"""


def font(color, inner):
    return f'<Font family="SYNC_TO_DEVICE" size="__SIZE__" weight="__WEIGHT__" color="{color}">{inner}</Font>'


def build():
    ticks = []
    for i in range(10):
        a = math.radians(i * 36 - 90)
        r1, r2 = RING_R - 14, RING_R - 30
        ticks.append(
            f'      <Line startX="{C + r1 * math.cos(a):.1f}" startY="{C + r1 * math.sin(a):.1f}" '
            f'endX="{C + r2 * math.cos(a):.1f}" endY="{C + r2 * math.sin(a):.1f}">'
            f'<Stroke color="{FAINT}" thickness="3" cap="ROUND"/></Line>'
        )
    d = RING_R * 2
    o = C - RING_R

    reading3 = font(ACCENT, ".") + font(INK, "<Template>%s%s%s" + params(digit(MILLIDAY, 2), digit(MILLIDAY, 1), digit(MILLIDAY, 0)) + "</Template>")
    reading2 = font(MUTED, ".") + font(INK, "<Template>%s%s" + params(digit(CENTIDAY, 1), digit(CENTIDAY, 0)) + "</Template>")
    date = font(INK, "<Template>%s@%s%s%s" + params(WEEK_YEAR, digit(DAY, 2), digit(DAY, 1), digit(DAY, 0)) + "</Template>")

    lines = []
    for i, name in enumerate(WEEKDAYS):
        # One line per weekday, shown only on its day; and a second set for the leap week
        # (days 364-370), which belongs to no quarter.
        normal = font(MUTED, f"<Template>{name} · W%s · Q%s" + params(ISO_WEEK, QUARTER_NUMBER) + "</Template>")
        leap = font(MUTED, f"<Template>{name} · W%s · leap" + params(ISO_WEEK) + "</Template>")
        show = f"({WD} == {i} &amp;&amp; {DAY} &lt; 364) ? 255 : 0"
        show_leap = f"({WD} == {i} &amp;&amp; {DAY} &gt;= 364) ? 255 : 0"
        lines.append(text_part(294, 34, 26, normal, ' alpha="0"').replace(
            "</PartText>", f'  <Transform target="alpha" value="{show}"/>\n    </PartText>'))
        lines.append(text_part(294, 34, 26, leap, ' alpha="0"').replace(
            "</PartText>", f'  <Transform target="alpha" value="{show_leap}"/>\n    </PartText>'))

    return f"""<?xml version="1.0" encoding="utf-8"?>
<!-- GENERATED by tools/gen_watchface.py; edit that, not this file.
     Earth Metric Time watch face, Watch Face Format version 3.
     Interactive: the day ring, .534 (thousandths of the UTC day), the date 2026@346, weekday/week/quarter.
     Ambient: the watch redraws about once a minute, which is too slow for a digit that changes every
     86.4 s, so ambient mode shows two digits (.53) and an outline ring instead of a stale third digit. -->
<WatchFace width="{SIZE}" height="{SIZE}" clipShape="CIRCLE">
  <Metadata key="CLOCK_TYPE" value="DIGITAL"/>
  <Metadata key="PREVIEW_TIME" value="07:48:57"/>
  <Scene backgroundColor="#FF000000">

    <!-- The whole day: a hairline ring with a tick at each tenth. -->
    <PartDraw x="0" y="0" width="{SIZE}" height="{SIZE}">
      <Ellipse x="{o}" y="{o}" width="{d}" height="{d}"><Stroke color="{HAIRLINE}" thickness="{STROKE}"/></Ellipse>
{chr(10).join(ticks)}
    </PartDraw>

    <!-- The day so far: a sun-coloured arc from .000 at the top, clockwise. Hidden in ambient mode. -->
    <PartDraw x="0" y="0" width="{SIZE}" height="{SIZE}">
      <Variant mode="AMBIENT" target="alpha" value="0"/>
      <Arc centerX="{C}" centerY="{C}" width="{d}" height="{d}" startAngle="0" endAngle="1" direction="CLOCKWISE">
        <Transform target="endAngle" value="{ANGLE}"/>
        <Stroke color="{ACCENT}" thickness="{STROKE}" cap="BUTT"/>
      </Arc>
    </PartDraw>

    <!-- Now: the ember point, carried round the ring by rotating its layer. -->
    <PartDraw x="0" y="0" width="{SIZE}" height="{SIZE}" pivotX="0.5" pivotY="0.5">
      <Transform target="angle" value="{ANGLE}"/>
      <Ellipse x="{C - 19}" y="{o - 19}" width="38" height="38"><Fill color="#FF000000"/></Ellipse>
      <Ellipse x="{C - 12}" y="{o - 12}" width="24" height="24"><Fill color="{ACCENT}"/></Ellipse>
    </PartDraw>

    <!-- .534 -->{text_part(118, 124, 112, reading3, "", "LIGHT").replace("</PartText>", '  <Variant mode="AMBIENT" target="alpha" value="0"/>' + chr(10) + "    </PartText>")}

    <!-- .53 in ambient mode -->{text_part(118, 124, 112, reading2, ' alpha="0"', "LIGHT").replace("</PartText>", '  <Variant mode="AMBIENT" target="alpha" value="255"/>' + chr(10) + "    </PartText>")}

    <!-- 2026@346 -->{text_part(246, 46, 38, date)}

    <!-- Thu · W50 · Q4 (weeks and quarters counted from 1) -->{"".join(lines)}
  </Scene>
</WatchFace>
"""


# ---------- --check: evaluate the expressions the face uses against the reference ----------

class F32(float):
    """A number that is rounded to 32-bit floating point after every operation."""
    @staticmethod
    def of(x):
        return F32(struct.unpack("f", struct.pack("f", float(x)))[0])
    def __add__(s, o): return F32.of(float(s) + float(o))
    def __sub__(s, o): return F32.of(float(s) - float(o))
    def __mul__(s, o): return F32.of(float(s) * float(o))
    def __truediv__(s, o): return F32.of(float(s) / float(o))
    def __mod__(s, o): return F32.of(math.fmod(float(s), float(o)))
    __radd__ = __add__
    def __rsub__(s, o): return F32.of(float(o) - float(s))
    __rmul__ = __mul__
    def __rtruediv__(s, o): return F32.of(float(o) / float(s))
    def __rmod__(s, o): return F32.of(math.fmod(float(o), float(s)))


_compiled = {}


def to_python(expr):
    if expr not in _compiled:
        _compiled[expr] = compile(_to_python(expr), "<wff>", "eval")
    return _compiled[expr]


def _to_python(expr):
    e = expr.replace("&amp;&amp;", " and ").replace("&lt;", "<").replace("&gt;", ">")
    m = re.fullmatch(r"(.*) \? 255 : 0", e)
    if m:
        e = f"(255 if ({m.group(1)}) else 0)"
    e = re.sub(r"\[([A-Z_]+)\]", r"SRC['\1']", e)
    return re.sub(r"(?<![\w.'])(\d+)(?![\w.'])", r"NUM(\1)", e)


def evaluate(expr, sources, num):
    env = {
        "SRC": {k: num(v) for k, v in sources.items()},
        "NUM": num,
        "floor": lambda x: num(math.floor(x)),
        "round": lambda x: num(math.floor(float(x) + 0.5)),
        "clamp": lambda x, lo, hi: num(min(max(x, lo), hi)),
    }
    return eval(to_python(expr), {"__builtins__": {}}, env)


def check():
    sys.path.insert(0, os.path.join(HERE, "..", "..", "..", "..", "reference"))
    import emt_ref
    import random
    rng = random.Random(346534)
    xml = open(OUT, encoding="utf-8").read()
    assert xml == build(), "watchface.xml is stale: run the generator"
    for name, e in (("WEEK_YEAR", WEEK_YEAR), ("DAY", DAY), ("MILLIDAY", MILLIDAY)):
        probe = digit(e, 0) if name != "WEEK_YEAR" else e
        assert probe in xml, f"{name} expression is not in the document"
    lo = emt_ref.days_from_civil(2001, 1, 1) * 86400
    hi = emt_ref.days_from_civil(2100, 1, 1) * 86400 - 1
    samples = [lo, hi, 1796906937]  # 2026@346.534
    for y in range(2001, 2100):     # every New Year, to the second either side, plus the day edges
        b = emt_ref.days_from_civil(y, 1, 1) * 86400
        samples += [b - 86401, b - 86400, b - 1, b, b + 1, b + 86399, b + 86400]
    samples += [rng.randint(lo, hi) for _ in range(3000)]
    offsets = [0, -300, -360, 60, 330, 345, 840, -720, 765, -570]
    checked = 0
    for mode_name, num in (("64-bit", float), ("32-bit", F32.of)):
        for whole_hours in (True, False):
            for i, sec in enumerate(samples):
                sec = min(max(sec, lo), hi)
                off = offsets[i % len(offsets)]
                local = sec + off * 60
                src = {
                    "SECONDS_IN_DAY": local % 86400,
                    "TIMEZONE_OFFSET_MINUTES_DST": off,
                    "HOURS_SINCE_EPOCH": sec // 3600 if whole_hours else sec / 3600,
                }
                f = emt_ref.from_unix_ns(sec * 10**9)
                got = {
                    "week_year": evaluate(WEEK_YEAR, src, num), "day": evaluate(DAY, src, num),
                    "week": evaluate(WEEK, src, num), "quarter": evaluate(QUARTER, src, num),
                    "weekday": evaluate(WD, src, num),
                }
                lab = emt_ref.labels(f["week_year"], f["day"])
                assert evaluate(ISO_WEEK, src, num) == lab["iso_week"], (mode_name, sec, off)
                if not lab["leap_week"]:
                    assert evaluate(QUARTER_NUMBER, src, num) == lab["quarter_number"], (mode_name, sec, off)
                for k, v in got.items():
                    assert v == f[k], (mode_name, whole_hours, sec, off, k, v, f[k])
                md = f["ns_of_day"] * 1000 // emt_ref.NS_PER_DAY
                assert evaluate(MILLIDAY, src, num) == md, (mode_name, sec, off)
                assert evaluate(CENTIDAY, src, num) == md // 10
                digits = "".join(str(int(evaluate(digit(MILLIDAY, p), src, num))) for p in (2, 1, 0))
                assert "." + digits == emt_ref.format_clock(sec * 10**9), (sec, digits)
                dd = "".join(str(int(evaluate(digit(DAY, p), src, num))) for p in (2, 1, 0))
                assert f"{int(got['week_year'])}@{dd}" == emt_ref.format_stamp(sec * 10**9, 0), (sec, dd)
                assert abs(evaluate(ANGLE, src, num) - 360 * f["ns_of_day"] / emt_ref.NS_PER_DAY) < 0.01
                shown = [k for k in range(7) if evaluate(f"({WD} == {k} &amp;&amp; {DAY} &lt; 364) ? 255 : 0", src, num)]
                leap = [k for k in range(7) if evaluate(f"({WD} == {k} &amp;&amp; {DAY} &gt;= 364) ? 255 : 0", src, num)]
                assert (leap if f["leap_week"] else shown) == [f["weekday"]] and not (shown if f["leap_week"] else leap)
                checked += 1
    print(f"watch face expressions: {checked} evaluations agree with reference/emt_ref.py "
          f"({len(samples)} instants 2001-2099 x 64-bit/32-bit arithmetic x whole/fractional hours source, "
          f"{len(offsets)} UTC offsets)")


if __name__ == "__main__":
    if "--check" in sys.argv:
        check()
    else:
        os.makedirs(os.path.dirname(OUT), exist_ok=True)
        with open(OUT, "w", encoding="utf-8") as fh:
            fh.write(build())
        print("wrote", os.path.normpath(OUT))
