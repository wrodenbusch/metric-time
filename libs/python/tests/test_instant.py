"""The EMT and Duration value types and the standard-library adapters."""
import datetime as dt
import pickle
import time

import pytest

import earthmetrictime as emt
from earthmetrictime import DAY, EMT, MILLIDAY, WEEK, Duration

T = EMT.parse("2026@346.53412")


def test_no_bare_year_anywhere():
    """SPEC section 2: no field or accessor called plain `year`."""
    for obj in (EMT, T, T.fields, Duration, emt):
        assert "year" not in dir(obj)
    assert "year" not in T.as_dict() and "year" not in emt.Fields._fields
    with pytest.raises(AttributeError):
        T.year  # noqa: B018


def test_immutable_hashable_ordered_picklable():
    with pytest.raises(AttributeError):
        T.unix_ns = 0
    with pytest.raises(AttributeError):
        T.week_year = 2027
    with pytest.raises(AttributeError):
        T.extra = 1
    with pytest.raises(AttributeError):
        Duration(1).ns = 2
    assert {T: 1}[EMT(T.unix_ns)] == 1 and hash(Duration(5)) == hash(Duration(5))
    assert EMT(1) < EMT(2) <= EMT(2) and EMT(3) > EMT(2) >= EMT(2) and EMT(1) != EMT(2)
    assert sorted([EMT(3), EMT(1), EMT(2)]) == [EMT(1), EMT(2), EMT(3)]
    assert EMT(1) != 1 and Duration(1) != 1 and EMT(1) != Duration(1)
    with pytest.raises(TypeError):
        EMT(1) < 2  # noqa: B015
    assert pickle.loads(pickle.dumps(T)) == T
    assert pickle.loads(pickle.dumps(Duration(7))) == Duration(7)
    assert eval(repr(T), {"EMT": EMT}) == T and eval(repr(DAY), {"Duration": Duration}) == DAY


def test_floats_are_refused():
    """SPEC section 4.5: never a binary floating-point day count (or any float) in the API."""
    for bad in (1.0, 1e18, True, "1", None):
        with pytest.raises(TypeError):
            EMT(bad)
    with pytest.raises(TypeError):
        EMT.from_unix_seconds(time.time())
    with pytest.raises(TypeError):
        EMT.of(2026, 346.0)
    with pytest.raises(TypeError):
        Duration(0.5)
    with pytest.raises(TypeError):
        Duration.of(days=0.5)
    with pytest.raises(TypeError):
        DAY * 0.5
    with pytest.raises(TypeError):
        T.stamp(3.0)
    with pytest.raises(TypeError):
        EMT.from_any(1796906937)


def test_constructors_agree():
    ns = T.unix_ns
    assert EMT.from_unix_ns(ns) == T
    assert EMT.from_unix_us(ns // 1000).unix_ns == ns - ns % 1000
    assert EMT.from_unix_ms(1796906937600) == EMT.from_unix_seconds(1796906937) + Duration(600_000_000)
    assert EMT.of(2026, 346, T.ns_of_day) == T
    assert EMT.from_mjd(61384, T.ns_of_day) == T and EMT.from_mjd(40587) == EMT(0)
    assert EMT.from_iso("2026-12-10T12:49:07.968Z") == T
    assert T.to_unix_seconds() == ns // 10**9 and T.to_unix_ms() == ns // 10**6
    assert EMT(-1).to_unix_seconds() == -1 and EMT(-1).to_unix_ms() == -1
    before, now, after = time.time_ns(), EMT.now(), time.time_ns()
    assert before <= now.unix_ns <= after
    assert before <= emt.now().unix_ns


def test_derived_fields():
    assert (T.week_year, T.day, T.weekday, T.week, T.quarter) == (2026, 346, 3, 49, 3)
    assert (T.iso_week, T.iso_weekday, T.weekday_name) == (50, 4, "Thursday")
    assert T.millidays == 534 and T.mjd_day == 61384 and T.unix_day == 20797
    assert T.long_year and T.year_length == 371 and not T.leap_week
    assert T.as_dict() == T.fields._asdict() and list(T.as_dict())[0] == "week_year"
    leap = EMT.parse("2026@368")
    assert leap.quarter == 4 and leap.leap_week and leap.week == 52 and leap.iso_week == 53
    assert leap.to_iso(0) == "2027-01-01T00:00:00Z"  # the SPEC's own example
    assert EMT(-1).ns_of_day == emt.NS_PER_DAY - 1 and EMT(-1).unix_day == -1


def test_format_spec():
    assert f"{T}" == "2026@346.53412"
    assert f"{T:.0}" == f"{T:date}" == "2026@346"
    assert f"{T:stamp.9}" == "2026@346.534120000"
    assert f"{T:time}" == "534emt" and f"{T:clock.5}" == ".53412" and f"{T:short}" == "@346.534"
    assert f"{T:restricted.3}" == "2026emt346.534" and f"{T:url.3}" == "2026%40346.534"
    assert f"{T:mjd}" == "mjd61384.53412" and f"{T:iso.0}" == "2026-12-10T12:49:07Z"
    for bad in ("year", ".x", "date.3", "stamp.", "5", ".٣"):
        with pytest.raises(ValueError):
            format(T, bad)


def test_precision_limits():
    assert T.stamp(18) == "2026@346.534120000000000000"
    for call in (lambda: T.stamp(19), lambda: T.stamp(-1), lambda: T.time(2), lambda: T.time(19),
                 lambda: T.clock(0), lambda: T.mjd(19), lambda: T.short(-1), lambda: T.to_iso(10),
                 lambda: Duration(1).format("d", 19), lambda: Duration(1).format("h")):
        with pytest.raises(ValueError):
            call()


def test_arithmetic():
    assert T + DAY == T.plus_days(1) and T + WEEK == T.plus_weeks(1) == T.plus_days(7)
    assert (T + WEEK).weekday == T.weekday and (T + DAY).day == 347
    assert T - DAY == T.plus_days(-1) and (T + MILLIDAY).millidays == 535
    assert (T + DAY) - T == DAY and T - T == Duration(0)
    assert T + dt.timedelta(days=1) == T + DAY == DAY + T == dt.timedelta(days=1) + T
    assert T - dt.timedelta(seconds=1) == EMT(T.unix_ns - 10**9)
    assert T.start_of_day() == EMT.parse("2026@346") and T.start_of_week() == EMT.parse("2026@343")
    assert T.start_of_week().weekday == 0 and T.start_of_week_year() == EMT.parse("2026@000")
    assert T.truncate(3) == EMT.parse("2026@346.534") and T.truncate(0) == T.start_of_day()
    assert EMT.parse("2026@370.5").plus_years(1) == EMT.parse("2027@363.5")
    with pytest.raises(ValueError):
        EMT.parse("2026@370.5").plus_years(1, overflow="raise")
    with pytest.raises(ValueError):
        T.plus_years(1, overflow="wrap")
    with pytest.raises(TypeError):
        T + 1
    with pytest.raises(TypeError):
        T + T


def test_duration():
    d = Duration.of(days=1, millidays=2, microdays=3, ns=4)
    assert d.ns == 86_400_000_000_000 + 2 * 86_400_000_000 + 3 * 86_400_000 + 4
    assert Duration() == Duration(0) and not Duration() and DAY
    assert DAY * 7 == 7 * DAY == WEEK and WEEK // 7 == DAY and WEEK // DAY == 7
    assert -DAY == Duration(-emt.NS_PER_DAY) and abs(-DAY) == DAY and DAY - DAY == Duration()
    assert DAY < WEEK and WEEK > DAY and DAY <= DAY and DAY >= DAY
    assert (WEEK + MILLIDAY) % DAY == MILLIDAY
    assert Duration.from_timedelta(dt.timedelta(hours=1, minutes=30)) == Duration.of(millidays=62, microdays=500)
    assert Duration.of(millidays=62, microdays=500).to_timedelta() == dt.timedelta(minutes=90)
    assert Duration(-1999).to_timedelta() == dt.timedelta(microseconds=-1)  # toward zero
    assert DAY + dt.timedelta(days=1) == dt.timedelta(days=1) + DAY == DAY * 2
    assert dt.timedelta(days=2) - DAY == DAY
    assert str(Duration.of(millidays=62, microdays=500)) == "0.062d"
    assert Duration(-5_400_000_000_000).format("md", 1) == "-62.5md"


def test_datetime_adapter():
    aware = dt.datetime(2026, 12, 10, 12, 49, 7, 968000, tzinfo=dt.timezone.utc)
    assert EMT.from_datetime(aware) == T == EMT.from_any(aware)
    assert EMT.from_datetime(aware.replace(tzinfo=None)) == T  # naive is UTC, never local
    tokyo = aware.astimezone(dt.timezone(dt.timedelta(hours=9)))
    assert EMT.from_datetime(tokyo) == T
    assert T.to_datetime() == aware and T.to_datetime().tzinfo is dt.timezone.utc
    assert EMT(T.unix_ns + 999).to_datetime() == aware          # truncated
    assert EMT(-1).to_datetime() == dt.datetime(1969, 12, 31, 23, 59, 59, 999999, tzinfo=dt.timezone.utc)
    assert EMT.from_date(dt.date(2027, 1, 1)).stamp(3) == "2026@368.000"
    assert EMT.from_any(dt.date(2027, 1, 1)) == EMT.from_date(dt.date(2027, 1, 1))
    assert T.to_date() == dt.date(2026, 12, 10)
    assert EMT.from_datetime(dt.datetime.min).to_datetime() == dt.datetime.min.replace(tzinfo=dt.timezone.utc)
    assert EMT.from_datetime(dt.datetime.max).to_datetime().replace(tzinfo=None) == dt.datetime.max
    with pytest.raises(OverflowError):
        EMT.parse("10000@000").to_datetime()
    with pytest.raises(OverflowError):
        EMT.parse("-0001@000").to_date()
    with pytest.raises(TypeError):
        EMT.from_datetime(dt.date(2026, 1, 1))
    with pytest.raises(TypeError):
        EMT.from_date(aware)


def test_from_any_text():
    assert EMT.from_any("2026@346.53412") == T == EMT.from_any(T)
    assert EMT.from_any("2026-12-10T12:49:07.968+00:00") == T
    with pytest.raises(ValueError):
        EMT.from_any("yesterday")
    with pytest.raises(TypeError):
        EMT.from_any(object())


def test_iso_text():
    f = EMT.from_iso
    assert f("1970-01-01") == EMT(0) == f("1970-01-01T00:00Z") == f("1970-01-01 00:00:00")
    assert f("1970-01-01T09:00:00+09:00") == EMT(0) == f("1969-12-31T19:00:00-0500") == f("1970-01-01T01:00+01")
    assert f("1970-01-01T00:00:00.000000001Z") == EMT(1) and f("1970-01-01T00:00:00,5Z") == EMT(5 * 10**8)
    assert f("0000-01-03") == EMT.parse("0000@000") and f("-0001-01-01").to_iso(0) == "-0001-01-01T00:00:00Z"
    assert f("+10000-01-01").to_iso(0) == "+10000-01-01T00:00:00Z"
    assert EMT(-1).to_iso() == "1969-12-31T23:59:59.999999999Z" and EMT(-1).to_iso(0) == "1969-12-31T23:59:59Z"
    assert f("2024-02-29").to_iso(0) == "2024-02-29T00:00:00Z"
    for bad in ("", "2026-12-10T12:48:60Z", "2026-02-30", "2026-13-01", "2026-12-10T24:00:00Z",
                "2026-12-10T12", "20261210", "2026-12-10 ", "-0000-01-01", "2026-12-10T12:00:00+25:00",
                "2026-12-10T12:00:00.1234567890Z", "2023-02-29", "２０２６-12-10"):
        with pytest.raises(ValueError):
            f(bad)


def test_logging_filter_carries_stamp_as_extra_field():
    import io
    import logging

    import earthmetrictime.logging as emt_logging

    stream = io.StringIO()
    handler = logging.StreamHandler(stream)
    handler.addFilter(emt_logging.EMTFilter(precision=3))
    handler.setFormatter(logging.Formatter("%(utc)s emt=%(emt)s %(message)s"))
    log = logging.getLogger("emt-test")
    log.propagate = False
    log.addHandler(handler)
    record = log.makeRecord("emt-test", logging.INFO, __file__, 1, "hello", (), None)
    record.created = 1796906937.6
    log.handle(record)
    assert stream.getvalue() == "2026-12-10T12:48:57.600Z emt=2026@346.534 hello\n"
    record.created = -0.25
    assert emt_logging.record_instant(record) == EMT(-250_000_000)


def test_review_nits_public_module_type_errors_and_subclasses():
    """Release review, 2026-12-10: tracebacks show the public path; every parser raises TypeError
    for non-str; arithmetic on a subclass keeps the subclass."""
    import pickle

    import earthmetrictime as emt
    from earthmetrictime import EMT, Duration, ParseError

    assert ParseError.__module__ == EMT.__module__ == Duration.__module__ == "earthmetrictime"
    for parser in (emt.parse, emt.parse_url, emt.parse_time, emt.parse_duration, emt.parse_words):
        with pytest.raises(TypeError):
            parser(b"2026@346.534")

    class Mine(EMT):
        __slots__ = ()

    m = Mine.parse("2026@346.534")
    for result in (m.plus_days(1), m.plus_weeks(1), m.plus_years(1), m.start_of_day(),
                   m.start_of_week(), m.start_of_week_year(), m.truncate(1),
                   m + Duration(1), m - Duration(1), m.next_quarterly(1, 1)):
        assert type(result) is Mine
    assert pickle.loads(pickle.dumps(EMT(5))) == EMT(5)
