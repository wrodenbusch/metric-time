#!/usr/bin/env python3
"""Batch-protocol driver for libs/python (see PROTOCOL.md). Calls the public API only."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "python", "src"))
import earthmetrictime as emt  # noqa: E402

FORMS = {"stamp": emt.format_stamp, "restricted": emt.format_restricted, "url": emt.format_url,
         "short": emt.format_short, "time": emt.format_time, "clock": emt.format_clock, "mjd": emt.format_mjd}


def answer(f):
    op = f[0]
    if op == "format":
        form, p, ns = f[1], int(f[2]), int(f[3])
        if form == "date":
            return emt.format_date(ns)
        return FORMS[form](ns, p)
    if op == "parse":
        return emt.parse(f[1])
    if op == "parseurl":
        return emt.parse_url(f[1])
    if op == "time":
        return emt.parse_time(f[1])
    if op == "fields":
        x = emt.from_unix_ns(int(f[1]))
        return " ".join(str(int(v)) for v in (x.week_year, x.day, x.ns_of_day, x.weekday, x.week,
                                              x.quarter, x.leap_week, x.long_year, x.mjd_day))
    if op == "duration":
        return emt.format_duration(int(f[3]), f[1], int(f[2]))
    if op == "parseduration":
        return emt.parse_duration(f[1])
    if op == "spoken":
        return emt.spoken(int(f[1]))
    if op == "plusyears":
        x = emt.from_unix_ns(int(f[1]))
        y, d = emt.plus_years(x.week_year, x.day, int(f[2]), {"clamp": "clamp", "error": "raise"}[f[3]])
        return emt.to_unix_ns(y, d, x.ns_of_day)
    if op == "yearinfo":
        y = int(f[1])
        return f"{emt.year_start(y)} {emt.year_length(y)}"
    if op == "fromfields":
        return emt.to_unix_ns(int(f[1]), int(f[2]), int(f[3]))
    if op == "native":  # EMT -> aware UTC datetime -> EMT, through the datetime adapter
        dt = emt.EMT.from_unix_ns(int(f[1])).to_datetime()
        return emt.EMT.from_datetime(dt).stamp(18)
    raise KeyError(op)


out = []
for line in sys.stdin.buffer.read().decode("utf-8").split("\n")[:-1]:
    try:
        out.append(str(answer(line.split("\t"))))
    except Exception:  # library errors and malformed requests
        out.append("ERR")
sys.stdout.write("\n".join(out) + ("\n" if out else ""))
