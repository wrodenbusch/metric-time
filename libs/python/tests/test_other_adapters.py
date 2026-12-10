"""arrow, pendulum and dateutil adapters. Each is skipped if its library is absent."""
import datetime as dt

import pytest

import earthmetrictime as emt
from earthmetrictime import EMT, Duration

T = EMT.parse("2026@346.534")          # 2026-12-10T12:48:57.6Z
UTC = dt.timezone.utc


def _in_datetime_range(vectors):
    lo, hi = EMT.from_datetime(dt.datetime.min).unix_ns, EMT.from_datetime(dt.datetime.max).unix_ns
    rows = [r for r in vectors["instants"] if lo <= int(r["unix_ns"]) <= hi]
    assert len(rows) == 6208        # the rest lie outside years 1-9999
    return rows


def test_datetime_every_vector_in_range(vectors):
    """Microsecond platform: rows in datetime's range, compared after flooring to the microsecond."""
    rows = _in_datetime_range(vectors)
    for r in rows:
        ns = int(r["unix_ns"])
        d = EMT(ns).to_datetime()
        back = EMT.from_datetime(d)
        assert back.unix_ns == ns - ns % 1000
        assert (back.week_year, back.day, back.weekday, back.week, back.quarter, back.mjd_day) == \
            (r["week_year"], r["day"], r["weekday"], r["week"], r["quarter"], r["mjd_day"])
        assert back.date() == r["date"] and back.stamp(3) == r["stamp3"] and back.stamp(5) == r["stamp5"]
        assert EMT.from_datetime(d.replace(tzinfo=None)) == back
    out_of_range = len(vectors["instants"]) - len(rows)
    assert out_of_range == 368


def test_arrow(vectors):
    arrow = pytest.importorskip("arrow")
    from earthmetrictime.arrow import from_arrow, now, to_arrow

    assert from_arrow(arrow.get("2026-12-10T12:48:57.6+00:00")) == T
    assert from_arrow(arrow.get("2026-12-10T21:48:57.6+09:00")) == T
    assert from_arrow(arrow.get("2027-01-01").to("Asia/Tokyo")).stamp(3) == "2026@368.000"
    a = to_arrow(T)
    assert isinstance(a, arrow.Arrow) and a.utcoffset() == dt.timedelta(0)
    assert a == arrow.get("2026-12-10T12:48:57.6+00:00") and EMT.from_any(a) == T
    assert abs((now() - emt.now()).ns) < 5 * 10**9
    with pytest.raises(TypeError):
        from_arrow(dt.datetime(2026, 1, 1))
    n = 0
    for r in _in_datetime_range(vectors):
        ns = int(r["unix_ns"])
        back = from_arrow(to_arrow(EMT(ns)))
        assert back.unix_ns == ns - ns % 1000 and back.stamp(5) == r["stamp5"]
        n += 1
    assert n == 6208


def test_pendulum(vectors):
    pendulum = pytest.importorskip("pendulum")
    from earthmetrictime.pendulum import from_pendulum, from_pendulum_duration, to_pendulum

    assert from_pendulum(pendulum.datetime(2026, 12, 10, 12, 48, 57, 600000)) == T
    assert from_pendulum(pendulum.datetime(2027, 1, 1, tz="Asia/Tokyo")).stamp(3) == "2026@367.625"
    p = to_pendulum(T)
    assert isinstance(p, pendulum.DateTime) and p.utcoffset() == dt.timedelta(0)
    assert p == pendulum.datetime(2026, 12, 10, 12, 48, 57, 600000) and EMT.from_any(p) == T
    assert p.week_of_year == T.iso_week
    assert from_pendulum_duration(pendulum.duration(minutes=90)) == Duration.of(millidays=62, microdays=500)
    with pytest.raises(ValueError):
        from_pendulum_duration(pendulum.duration(months=1))
    with pytest.raises(TypeError):
        from_pendulum(dt.datetime(2026, 1, 1))
    n = 0
    for r in _in_datetime_range(vectors):
        ns = int(r["unix_ns"])
        back = from_pendulum(to_pendulum(EMT(ns)))
        assert back.unix_ns == ns - ns % 1000 and back.stamp(5) == r["stamp5"]
        n += 1
    assert n == 6208


def test_dateutil(vectors):
    pytest.importorskip("dateutil")
    from dateutil import rrule

    from earthmetrictime.dateutil import from_rrule, parse

    assert parse("10 Dec 2026 12:48:57.6 UTC") == T
    assert parse("2026-12-10 12:48:57.6") == T                  # no zone: UTC, never local
    assert parse("Thu, 10 Dec 2026 07:48:57.6 -0500") == T
    assert parse("2026-12-31 19:00 -05:00").stamp(3) == "2026@368.000"
    assert parse("December 10, 2026", default=dt.datetime(2000, 1, 1)).date() == "2026@346"
    assert parse("12:00").to_iso(0) == "1970-01-01T12:00:00Z"   # not "today"
    with pytest.raises(ValueError):
        parse("not a date at all")
    weekly = rrule.rrule(rrule.WEEKLY, dtstart=dt.datetime(2026, 12, 10, tzinfo=UTC), count=5)
    got = from_rrule(weekly)
    assert [t.date() for t in got] == ["2026@346", "2026@353", "2026@360", "2026@367", "2027@003"]
    assert len(from_rrule(rrule.rrule(rrule.DAILY, dtstart=dt.datetime(2026, 1, 1)), limit=3)) == 3
    n = 0
    for r in _in_datetime_range(vectors)[::7]:       # dateutil's parser is slow; every 7th row
        ns = int(r["unix_ns"])
        d = EMT(ns).to_datetime()
        if d.year < 1000:
            continue                                  # dateutil misreads short years
        assert parse(d.isoformat()).unix_ns == ns - ns % 1000
        n += 1
    assert n > 700
