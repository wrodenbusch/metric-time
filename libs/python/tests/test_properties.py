"""Property-style tests beyond the vectors: seeded random instants checked against the
reference implementation and against the round-trip law of SPEC section 3."""
import random

import pytest

import earthmetrictime as emt
from earthmetrictime import EMT, Duration

DAY = emt.NS_PER_DAY


def _instants(seed, n):
    rng = random.Random(seed)
    out = [0, -1, 1, DAY - 1, DAY, -DAY, -DAY - 1]
    for _ in range(n):
        span = rng.choice((10**12, 10**15, 10**18, 2 * 10**20, 10**22))
        out.append(rng.randint(-span, span))
    return out


def test_matches_reference_fields_and_formats(ref):
    for ns in _instants(1, 20000):
        assert emt.from_unix_ns(ns)._asdict() == ref.from_unix_ns(ns)
        p = ns % 19
        assert emt.format_stamp(ns, p) == ref.format_stamp(ns, p)
        assert emt.format_restricted(ns, p) == ref.format_restricted(ns, p)
        assert emt.format_url(ns, p) == ref.format_url(ns, p)
        assert emt.format_short(ns, p) == ref.format_short(ns, p)
        assert emt.format_mjd(ns, p) == ref.format_mjd(ns, p)
        if p >= 3:
            assert emt.format_time(ns, p) == ref.format_time(ns, p)
        if p >= 1:
            assert emt.format_clock(ns, p) == ref.format_clock(ns, p)
        for unit in ("d", "md", "ud", "µd"):
            assert emt.format_duration(ns, unit, p) == ref.format_duration(ns, unit, p)


def test_round_trip_law_every_precision():
    """parse(format(t, p)) <= t < parse(format(t, p)) + 10**-p day."""
    for ns in _instants(2, 4000):
        t = EMT(ns)
        assert EMT.of(t.week_year, t.day, t.ns_of_day) == t
        for p in range(0, 19):
            for text, parser in ((t.stamp(p), EMT.parse), (t.restricted(p), EMT.parse),
                                 (t.url(p), EMT.parse_url), (t.mjd(p), EMT.parse)):
                start = parser(text).unix_ns
                assert start <= ns, (ns, p, text)
                if p <= 11:   # 10**-p day is a whole number of nanoseconds: the law is exact
                    assert (ns - start) * 10**p < DAY, (ns, p, text)
                else:         # the floored start may sit up to 1 ns below the true start
                    assert (ns - start - 1) * 10**p < DAY, (ns, p, text)
            if p >= 3:
                assert emt.parse_time(t.time(p)) <= t.ns_of_day
                slack = 0 if p <= 11 else 1
                assert (t.ns_of_day - emt.parse_time(t.time(p)) - slack) * 10**p < DAY
            assert 0 <= ns - EMT.parse(t.stamp(18)).unix_ns <= 1


def test_no_precision_round_trips_every_nanosecond(ref):
    """A finding, pinned so that it is noticed if the reference changes: formatting truncates
    below the nanosecond and parsing floors again, so even 18 digits can come back 1 ns early."""
    t = EMT(-1)
    assert t.stamp(18) == ref.format_stamp(-1, 18) == "1970@002.999999999999988425"
    assert EMT.parse(t.stamp(18)).unix_ns == ref.parse(ref.format_stamp(-1, 18)) == -2


def test_mutated_stamps_agree_with_reference_parser(ref):
    """Random edits of valid strings: both parsers accept or reject together, with equal results."""
    rng = random.Random(3)
    alphabet = "0123456789@.-+ emtMJDjd%Z\n"
    checked = rejected = 0
    for ns in _instants(4, 3000):
        t = EMT(ns)
        for text in (t.stamp(rng.randint(0, 6)), t.mjd(rng.randint(0, 6)), t.restricted(3), t.time(4)):
            chars = list(text)
            for _ in range(rng.randint(1, 2)):
                i = rng.randrange(len(chars) + 1)
                op = rng.random()
                if op < 0.4 and i < len(chars):
                    chars[i] = rng.choice(alphabet)
                elif op < 0.7:
                    chars.insert(i, rng.choice(alphabet))
                elif i < len(chars):
                    del chars[i]
            mutated = "".join(chars)
            for mine, theirs in ((emt.parse, ref.parse), (emt.parse_time, ref.parse_time),
                                 (emt.parse_url, ref.parse_url)):
                try:
                    want = theirs(mutated)
                except ValueError:
                    with pytest.raises(ValueError):
                        mine(mutated)
                    rejected += 1
                else:
                    assert mine(mutated) == want
                checked += 1
    assert checked > 30000 and rejected > 10000


def test_calendar_invariants():
    long_years = 0
    for y in range(2000, 2400):
        n = emt.year_length(y)
        assert n in (364, 371)
        long_years += n == 371
        start = EMT.of(y, 0)
        assert start.weekday == 0 and start.week == 0 and start.quarter == 0
        last = EMT.of(y, n - 1, DAY - 1)
        assert last.weekday == 6 and (last + Duration(1)).week_year == y + 1
        assert last.leap_week == (n == 371) and last.long_year == (n == 371)
    assert long_years == 71  # SPEC 2.5: 71 long years in every 400


def test_iso_round_trip_and_agreement_with_datetime():
    import datetime as dt
    for ns in _instants(5, 5000):
        t = EMT(ns)
        assert EMT.from_iso(t.to_iso()) == t
        if abs(ns) < 10**18:
            d = t.to_datetime()
            assert d.tzinfo is dt.timezone.utc
            assert EMT.from_datetime(d).unix_ns == ns - ns % 1000
            assert t.to_iso(6) == d.strftime("%Y-%m-%dT%H:%M:%S.%fZ")
            iso = d.isocalendar()
            assert (t.week_year, t.iso_week, t.iso_weekday) == (iso[0], iso[1], iso[2])
            assert t.weekday == d.weekday()
            assert t.to_date() == d.date() and EMT.from_date(d.date()) == t.start_of_day()


def test_plus_years_keeps_day_and_time():
    rng = random.Random(6)
    for ns in _instants(7, 3000):
        t = EMT(ns)
        n = rng.randint(-500, 500)
        r = t.plus_years(n)
        assert r.week_year == t.week_year + n and r.ns_of_day == t.ns_of_day
        assert r.day == t.day or (t.leap_week and not r.long_year and r.day == 363)
        if r.day == t.day:
            assert t.plus_years(n, overflow="raise") == r
            assert r.plus_years(-n) == t
