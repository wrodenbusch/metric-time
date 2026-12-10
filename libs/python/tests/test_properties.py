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


def test_round_trip_laws_every_precision(ref):
    """SPEC section 3: parse(format(t, p)) <= t, within 10**-p day; format(parse(s), p) == s;
    and 14 or more digits carry a nanosecond exactly."""
    for ns in _instants(2, 4000):
        t = EMT(ns)
        assert EMT.of(t.week_year, t.day, t.ns_of_day) == t
        for p in range(0, 19):
            for fmt, parser in ((t.stamp, EMT.parse), (t.restricted, EMT.parse),
                                (t.url, EMT.parse_url), (t.mjd, EMT.parse)):
                text = fmt(p)
                back = parser(text)
                assert back.unix_ns <= ns and (ns - back.unix_ns) * 10**p < DAY, (ns, p, text)
                assert getattr(back, fmt.__name__)(p) == text, (ns, p, text)
                if p >= 14:
                    assert back == t, (ns, p, text)
            assert emt.parse(t.stamp(p)) == ref.parse(ref.format_stamp(ns, p)) == t.truncate(p).unix_ns
            if p >= 3:
                tod = emt.parse_time(t.time(p))
                assert tod <= t.ns_of_day and (t.ns_of_day - tod) * 10**p < DAY
                assert tod == ref.parse_time(t.time(p)) and (p < 14 or tod == t.ns_of_day)
        assert EMT.parse(t.lossless()) == t


def test_microsecond_rule_for_datetime():
    """The same rule at datetime's resolution: once 10**-p day is under a microsecond
    (11 digits), text carries a datetime exactly."""
    import datetime as dt
    rng = random.Random(8)
    for _ in range(3000):
        d = dt.datetime(1970, 1, 1, tzinfo=dt.timezone.utc) + dt.timedelta(microseconds=rng.randint(-6 * 10**16, 2 * 10**17))
        t = EMT.from_datetime(d)
        for p in (11, 12, 14, 18):
            assert emt.parse_datetime(t.stamp(p)) == d
            assert emt.parse_datetime(t.mjd(p)) == d
        assert emt.parse_datetime(t.stamp(3)) == t.truncate(3).to_datetime()
        assert EMT.parse(t.stamp(14)).to_datetime() == d
    with pytest.raises(OverflowError):
        emt.parse_datetime("10000@000")
    with pytest.raises(emt.ParseError):
        emt.parse_datetime("2025@364")


def test_duration_text_agrees_with_reference(ref):
    for ns in _instants(10, 3000):
        d = Duration(ns)
        for unit in ("d", "md", "ud"):
            for p in (0, 3, 11, 18):
                text = d.format(unit, p)
                back = Duration.parse(text)
                assert back.ns == ref.parse_duration(text)
                assert abs(back.ns) <= abs(ns) and (back.ns == 0 or (back.ns < 0) == (ns < 0))
                if p <= 3:   # the unit step is a whole number of nanoseconds: text is stable
                    assert back.format(unit, p) == text or back.ns == 0
        assert abs(ns - Duration.parse(d.format("d", 18)).ns) <= 1
    # Pinned: durations still parse by truncation (draft 3), so unlike instants they can lose a
    # nanosecond per format/parse cycle at high precision. Reported to the spec owner.
    assert Duration.parse(Duration(86_399_999_999_999).format("d", 18)).ns == 86_399_999_999_998 \
        == ref.parse_duration(ref.format_duration(86_399_999_999_999, "d", 18))


def test_mutated_stamps_agree_with_reference_parser(ref):
    """Random edits of valid strings: both parsers accept or reject together, with equal results."""
    rng = random.Random(3)
    alphabet = "0123456789@.-+ emtMJDjdu\u00b5%Z\n"
    checked = rejected = 0
    for ns in _instants(4, 3000):
        t = EMT(ns)
        for text in (t.stamp(rng.randint(0, 6)), t.mjd(rng.randint(0, 6)), t.restricted(3), t.time(4),
                     Duration(ns).format(rng.choice(("d", "md", "ud")), rng.randint(0, 4))):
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
                                 (emt.parse_url, ref.parse_url), (emt.parse_duration, ref.parse_duration)):
                try:
                    want = theirs(mutated)
                except ValueError:
                    with pytest.raises(ValueError):
                        mine(mutated)
                    rejected += 1
                else:
                    assert mine(mutated) == want
                checked += 1
    assert checked > 50000 and rejected > 20000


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
