"""SPEC section 5.3: every case in vectors/vectors.json, through both the functional API and
the EMT / Duration classes."""
import pytest

import earthmetrictime as emt
from earthmetrictime import EMT, Duration

FIELDS = ("week_year", "day", "ns_of_day", "weekday", "week", "quarter", "leap_week",
          "long_year", "mjd_day")


def test_instants_fields(vectors):
    n = 0
    for row in vectors["instants"]:
        ns = int(row["unix_ns"])
        f = emt.from_unix_ns(ns)
        t = EMT(ns)
        for name in FIELDS:
            want = int(row[name]) if name == "ns_of_day" else row[name]
            assert getattr(f, name) == want, (row["unix_ns"], name)
            assert getattr(t, name) == want, (row["unix_ns"], name)
            assert type(getattr(t, name)) is type(want)
        assert emt.to_unix_ns(f.week_year, f.day, f.ns_of_day) == ns
        assert EMT.of(t.week_year, t.day, t.ns_of_day) == t
        n += 1
    assert n == 6576


def test_instants_formats(vectors):
    n = 0
    for row in vectors["instants"]:
        ns = int(row["unix_ns"])
        t = EMT(ns)
        got = {
            "date": t.date(), "stamp3": t.stamp(3), "stamp5": t.stamp(), "stamp9": t.stamp(9),
            "restricted3": t.restricted(3), "url3": t.url(3), "short3": t.short(),
            "time3": t.time(), "time5": t.time(5), "clock3": t.clock(), "clock5": t.clock(5),
            "mjd0": t.mjd(0), "mjd3": t.mjd(3), "mjd5": t.mjd(),
        }
        for key, value in got.items():
            assert value == row[key], (row["unix_ns"], key)
        assert emt.format_stamp(ns, 0) == emt.format_date(ns) == row["date"]
        assert emt.format_stamp(ns) == str(t) == format(t, "") == row["stamp5"]
        assert f"{t:.3}" == row["stamp3"] and f"{t:time.5}" == row["time5"]
        assert f"{t:mjd.3}" == row["mjd3"] and f"{t:date}" == row["date"]
        assert emt.format_restricted(ns, 3) == row["restricted3"]
        assert emt.format_url(ns, 3) == row["url3"]
        assert emt.format_short(ns) == row["short3"]
        assert emt.format_time(ns) == row["time3"]
        assert emt.format_clock(ns, 5) == row["clock5"]
        assert emt.format_mjd(ns, 3) == row["mjd3"]
        n += 1
    assert n == 6576


def test_instants_round_trip_through_text(vectors):
    """parse(format(t, p)) <= t < parse(format(t, p)) + 10**-p day, for every form that parses."""
    for row in vectors["instants"]:
        ns = int(row["unix_ns"])
        for key, digits, parser in (
            ("date", 0, emt.parse), ("stamp3", 3, emt.parse), ("stamp5", 5, emt.parse),
            ("stamp9", 9, emt.parse), ("restricted3", 3, emt.parse), ("url3", 3, emt.parse_url),
            ("mjd0", 0, emt.parse), ("mjd3", 3, emt.parse), ("mjd5", 5, emt.parse),
        ):
            start = parser(row[key])
            assert start <= ns and (ns - start) * 10**digits < emt.NS_PER_DAY, (row["unix_ns"], key)
            assert EMT(ns).truncate(digits).unix_ns == start, (row["unix_ns"], key)
        assert emt.parse_time(row["time5"]) <= int(row["ns_of_day"])
        assert emt.is_stamp(row["stamp5"]) and not emt.is_stamp(row["restricted3"])


def test_parse_ok(vectors):
    assert len(vectors["parse_ok"]) == 29
    for case in vectors["parse_ok"]:
        assert emt.parse(case["input"]) == int(case["unix_ns"]), case
        assert EMT.parse(case["input"]).unix_ns == int(case["unix_ns"]), case


def test_parse_bad(vectors):
    assert len(vectors["parse_bad"]) == 41
    for text in vectors["parse_bad"]:
        with pytest.raises(emt.ParseError):
            emt.parse(text)
        with pytest.raises(ValueError):
            EMT.parse(text)
        assert not emt.is_stamp(text)


def test_parse_url_ok(vectors):
    assert len(vectors["parse_url_ok"]) == 3
    for case in vectors["parse_url_ok"]:
        assert emt.parse_url(case["input"]) == int(case["unix_ns"])
        assert EMT.parse_url(case["input"]).unix_ns == int(case["unix_ns"])


def test_time_ok(vectors):
    assert len(vectors["time_ok"]) == 9
    for case in vectors["time_ok"]:
        assert emt.parse_time(case["input"]) == int(case["ns_of_day"]), case


def test_time_bad(vectors):
    assert len(vectors["time_bad"]) == 17
    for text in vectors["time_bad"]:
        with pytest.raises(emt.ParseError):
            emt.parse_time(text)


def test_years(vectors):
    assert len(vectors["years"]) == 863
    for row in vectors["years"]:
        y = row["week_year"]
        assert emt.year_start(y) == row["start_unix_day"]
        assert emt.year_length(y) == row["length"]
        assert emt.is_long_year(y) == (row["length"] == 371)
        first = EMT.of(y, 0)
        assert first.unix_day == row["start_unix_day"] and first.weekday == 0
        assert first.year_length == row["length"]
        assert EMT.of(y, row["length"] - 1).plus_days(1) == EMT.of(y + 1, 0)
        with pytest.raises(ValueError):
            EMT.of(y, row["length"])


def test_plus_years(vectors):
    assert len(vectors["plus_years"]) == 9
    for case in vectors["plus_years"]:
        want = (case["result_week_year"], case["result_day"])
        assert emt.plus_years(case["week_year"], case["day"], case["years"]) == want
        t = EMT.of(case["week_year"], case["day"], 12345)
        r = t.plus_years(case["years"])
        assert (r.week_year, r.day, r.ns_of_day) == want + (12345,)
        if case["clamped"]:
            with pytest.raises(ValueError):
                emt.plus_years(case["week_year"], case["day"], case["years"], overflow="raise")
            with pytest.raises(ValueError):
                t.plus_years(case["years"], overflow="raise")
        else:
            assert emt.plus_years(case["week_year"], case["day"], case["years"], overflow="raise") == want
            assert t.plus_years(case["years"], overflow="raise") == r


def test_durations(vectors):
    assert len(vectors["durations"]) == 9
    for case in vectors["durations"]:
        ns = int(case["ns"])
        d = Duration(ns)
        assert emt.format_duration(ns, "d", 3) == str(d) == d.format() == case["d3"]
        assert d.format("d", 6) == case["d6"]
        assert d.format("md", 1) == case["md1"]
        assert d.format("md", 0) == case["md0"]
        assert d.format("ud", 0) == d.format("µd", 0) == case["ud0"]


def test_spec_version(vectors):
    assert vectors["spec_version"] == emt.SPEC_VERSION


def test_roundtrip(vectors):
    """Draft 2 rule: parsing returns the earliest nanosecond inside the named interval."""
    assert len(vectors["roundtrip"]) == 407
    for row in vectors["roundtrip"]:
        ns = int(row["unix_ns"])
        t = EMT(ns)
        for p in (12, 14, 18):
            stamp, mjd, want = row[f"stamp{p}"], row[f"mjd{p}"], int(row[f"parsed{p}"])
            assert t.stamp(p) == stamp and t.mjd(p) == mjd, (row["unix_ns"], p)
            assert emt.parse(stamp) == want == emt.parse(mjd), (row["unix_ns"], p)
            assert EMT.parse(stamp).unix_ns == want == t.truncate(p).unix_ns
            assert emt.format_stamp(want, p) == stamp and emt.format_mjd(want, p) == mjd
            assert emt.parse(t.restricted(p)) == want == emt.parse_url(t.url(p))
        assert int(row["parsed14"]) == ns == int(row["parsed18"])
        assert t.time(18) == row["time18"]
        assert emt.parse_time(row["time18"]) == t.ns_of_day
        assert EMT.parse(t.lossless()) == t and len(t.lossless()) <= len(row["stamp14"])


def test_duration_ok(vectors):
    assert len(vectors["duration_ok"]) == 27  # draft 7 appended 10 cases (dd, cd)
    for case in vectors["duration_ok"]:
        assert emt.parse_duration(case["input"]) == int(case["ns"]), case
        assert Duration.parse(case["input"]).ns == int(case["ns"]), case


def test_duration_bad(vectors):
    assert len(vectors["duration_bad"]) == 26  # draft 7: 1dd and 1cd removed, 8 added
    for text in vectors["duration_bad"]:
        with pytest.raises(emt.ParseError):
            emt.parse_duration(text)
        with pytest.raises(ValueError):
            Duration.parse(text)


def test_duration_roundtrip(vectors):
    """Draft 5: durations parse by the same earliest-value rule, applied to the magnitude."""
    assert len(vectors["duration_roundtrip"]) == 200
    for row in vectors["duration_roundtrip"]:
        ns = int(row["ns"])
        d = Duration(ns)
        for key, unit, p in (("d18", "d", 18), ("d14", "d", 14), ("md15", "md", 15),
                             ("ud12", "ud", 12), ("d6", "d", 6)):
            assert d.format(unit, p) == row[key], (row["ns"], key)
            back = Duration.parse(row[key])
            assert back.ns == int(row["parsed_" + key]) == emt.parse_duration(row[key]), (row["ns"], key)
            assert back.format(unit, p) == row[key]
        assert Duration.parse(row["d14"]) == d


def test_spoken(vectors):
    assert len(vectors["spoken"]) == 1000
    for row in vectors["spoken"]:
        assert emt.spoken(row["millidays"]) == row["text"]
        assert EMT(row["millidays"] * emt.NS_PER_MILLIDAY + 5).spoken() == row["text"]
    for bad in (-1, 1000):
        with pytest.raises(ValueError):
            emt.spoken(bad)
    with pytest.raises(TypeError):
        emt.spoken(534.0)
