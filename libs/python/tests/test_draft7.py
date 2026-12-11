"""SPEC draft 7: deciday and centiday, the unit constants, durations in words (section 3b), and
moons (section 3a). The sections units, duration_units, duration_words, duration_words_ok,
duration_words_bad, moons and moons_bad are read in full from vectors/vectors.json."""
import random

import pytest

import earthmetrictime as emt
from earthmetrictime import EMT, Duration, ParseError


def test_units(vectors):
    rows = vectors["units"]
    assert len(rows) == 5
    assert [(r["name"], r["symbol"], int(r["ns"])) for r in rows] == list(emt.UNITS)
    for r in rows:
        const = getattr(emt, r["name"])
        assert isinstance(const, Duration) and const.ns == int(r["ns"])
        assert type(const.ns) is int
        assert Duration.parse("1" + r["symbol"]) == const
        assert emt.auto_unit(int(r["ns"])) == r["symbol"]
    assert emt.NS_PER_DECIDAY == emt.DECIDAY.ns and emt.NS_PER_CENTIDAY == emt.CENTIDAY.ns
    assert Duration.of(decidays=1, centidays=1) == emt.DECIDAY + emt.CENTIDAY


def test_duration_units(vectors):
    rows = vectors["duration_units"]
    assert len(rows) == 52
    n = 0
    for r in rows:
        ns = int(r["ns"])
        for key in ("dd0", "dd3", "dd13", "cd0", "cd2", "cd12"):
            unit, precision = key[:2], int(key[2:])
            assert emt.format_duration(ns, unit, precision) == r[key], (ns, key)
            assert Duration(ns).format(unit, precision) == r[key], (ns, key)
            assert emt.parse_duration(r[key]) == int(r["parsed_" + key]), (ns, key)
            n += 1
    assert n == 52 * 6
    assert str(Duration(emt.CENTIDAY.ns * 2)) == "0.020d"  # the default output is unchanged


def _words_key(key):
    style, rest = key.split("_")
    if rest in ("short", "formal"):  # auto_short / auto_formal
        return "auto", rest, 0
    unit = rest.rstrip("0123456789")
    return unit, style, int(rest[len(unit):])


def test_duration_words(vectors):
    rows = vectors["duration_words"]
    assert len(rows) == 50
    n = 0
    for r in rows:
        ns = int(r["ns"])
        for key, want in r.items():
            if key == "ns":
                continue
            unit, style, precision = _words_key(key)
            assert emt.duration_words(ns, unit, style, precision) == want, (ns, key)
            assert Duration(ns).words(unit, style, precision) == want, (ns, key)
            # Every written form reads back to the start of its interval, as parse_duration does.
            sym = emt.auto_unit(ns) if unit == "auto" else unit
            assert emt.parse_duration_words(want) == emt.parse_duration(emt.format_duration(ns, sym, precision))
            n += 1
    assert n == 50 * 14


def test_duration_words_ok(vectors):
    rows = vectors["duration_words_ok"]
    assert len(rows) == 19
    for r in rows:
        assert emt.parse_duration_words(r["input"]) == int(r["ns"]), r
        assert Duration.parse_words(r["input"]).ns == int(r["ns"]), r


def test_duration_words_bad(vectors):
    bad = vectors["duration_words_bad"]
    assert len(bad) == 24
    for s in bad:
        with pytest.raises(ParseError):
            emt.parse_duration_words(s)


def test_moons(vectors):
    rows = vectors["moons"]
    assert len(rows) == 377
    for r in rows:
        y, d = r["week_year"], r["day"]
        lab = emt.labels(y, d)
        t = EMT.of(y, d, 1)
        assert (lab.moon, lab.day_of_moon) == (t.moon, t.day_of_moon) == (r["moon"], r["day_of_moon"]), r
        assert emt.words(y, d, "moon") == t.words("moon") == r["words"], r
        assert emt.parse_words(r["words"]) == (y, d), r
        assert EMT.parse_words(r["words"]) == t.start_of_day()


def test_moons_bad(vectors):
    bad = vectors["moons_bad"]
    assert len(bad) == 14
    for s in bad:
        with pytest.raises(ParseError):
            emt.parse_words(s)


# ---------- beyond the vectors ----------

def test_spec_examples():
    assert EMT.parse("2026@346").words("moon") == "moon 13, day 11, 2026"
    assert EMT.parse("2026@094").words("moon") == "moon 4, day 11, 2026"
    assert all(EMT.of(2026, (m - 1) * 28 + 12).weekday_name == "Saturday" for m in range(1, 14))
    minutes = 60 * 10**9
    assert Duration(30 * minutes).words() == "2 centi"
    assert Duration(180 * minutes).words() == "1 deci"
    assert Duration(36 * 60 * minutes).words() == "1 day"
    assert Duration.parse("2cd").words(style="formal") == "2 centidays"
    assert Duration.parse("1dd") == emt.DECIDAY


def test_against_reference(ref):
    rng = random.Random(7)
    for _ in range(5000):
        ns = rng.choice((1, -1)) * rng.randrange(10 ** rng.randrange(1, 17))
        unit = rng.choice(("auto", "d", "dd", "cd", "md", "ud", "µd"))
        style = rng.choice(("short", "formal"))
        p = rng.randrange(0, 6)
        assert emt.duration_words(ns, unit, style, p) == ref.duration_words(ns, unit, style, p)
        for u in ("dd", "cd"):
            assert emt.format_duration(ns, u, p) == ref.format_duration(ns, u, p)
    for _ in range(2000):
        y = rng.randrange(-3000, 12000)
        d = rng.randrange(emt.year_length(y))
        assert emt.labels(y, d)._asdict() == ref.labels(y, d)
        assert emt.words(y, d, "moon") == ref.words(y, d, "moon")


def test_parse_duration_words_mutations_agree_with_reference(ref):
    rng = random.Random(77)
    alphabet = "0123456789.- abcdeilmnorsty"
    for _ in range(20000):
        ns = rng.randrange(-10**15, 10**15)
        s = list(emt.duration_words(ns, rng.choice(("auto", "d", "dd", "cd", "md", "ud")),
                                    rng.choice(("short", "formal")), rng.randrange(3)))
        for _ in range(rng.randrange(1, 3)):
            i = rng.randrange(len(s) + 1)
            op = rng.randrange(3)
            if op == 0 and s:
                del s[min(i, len(s) - 1)]
            elif op == 1:
                s.insert(i, rng.choice(alphabet))
            elif s:
                s[min(i, len(s) - 1)] = rng.choice(alphabet)
        text = "".join(s)
        try:
            want = ref.parse_duration_words(text)
        except ValueError:
            with pytest.raises(ParseError):
                emt.parse_duration_words(text)
        else:
            assert emt.parse_duration_words(text) == want, text


@pytest.mark.parametrize("call, exc", [
    (lambda: emt.duration_words(1, "h"), ValueError),
    (lambda: emt.duration_words(1, style="casual"), ValueError),
    (lambda: emt.duration_words(1.5), TypeError),
    (lambda: emt.parse_duration_words(b"2 centi"), TypeError),
    (lambda: emt.format_duration(1, "kd"), ValueError),
    (lambda: Duration.of(centidays=0.5), TypeError),
])
def test_errors(call, exc):
    with pytest.raises(exc):
        call()
