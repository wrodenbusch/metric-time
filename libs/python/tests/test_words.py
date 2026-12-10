"""SPEC section 3a (draft 6): 1-based labels, dates in words, strict reading and recurrences.
The vector sections words, words_bad, recur_quarter, recur_year and next_quarterly are read in
full from vectors/vectors.json, through the functions and through the EMT class."""
import random

import pytest

import earthmetrictime as emt
from earthmetrictime import EMT, Labels, ParseError

STYLES = ("day", "quarter", "season", "year", "week", "display")
LABELS = ("iso_week", "iso_weekday", "quarter_number", "week_of_quarter", "weekday_name", "leap_week")


def _day(row):
    return int(row["day"].rsplit(" ", 1)[1])  # the "day" style is "<year> day <ddd>"


def test_words_vectors(vectors):
    rows = vectors["words"]
    assert len(rows) == 377
    for row in rows:
        y, d = row["week_year"], _day(row)
        lab = emt.labels(y, d)
        t = EMT.of(y, d, 12345)
        for name in LABELS:
            assert getattr(lab, name) == row[name], (y, d, name)
            assert getattr(t, name) == row[name], (y, d, name)
        assert t.labels == lab
        for style in STYLES:
            assert emt.words(y, d, style) == row[style], (y, d, style)
            assert t.words(style) == row[style], (y, d, style)
        assert t.words() == row["quarter"]
        # Every written form except "display" (which has no year) reads back to the same day.
        for style in ("day", "quarter", "season", "year", "week"):
            assert emt.parse_words(row[style]) == (y, d), row[style]
            assert EMT.parse_words(row[style]) == t.start_of_day()


def test_words_bad(vectors):
    bad = vectors["words_bad"]
    assert len(bad) == 17
    for s in bad:
        with pytest.raises(ParseError):
            emt.parse_words(s)
        with pytest.raises(ValueError):
            EMT.parse_words(s)


def test_recur_quarter(vectors):
    rows = vectors["recur_quarter"]
    assert len(rows) == 60
    for r in rows:
        got = emt.nth_weekday_of_quarter(r["week_year"], r["quarter_number"], r["n"], r["iso_weekday"])
        assert got == r["day"], r


def test_recur_year(vectors):
    rows = vectors["recur_year"]
    assert len(rows) == 25
    for r in rows:
        assert emt.nth_weekday_of_year(r["week_year"], r["n"], r["iso_weekday"]) == r["day"], r


def test_next_quarterly(vectors):
    rows = vectors["next_quarterly"]
    assert len(rows) == 60
    for r in rows:
        after, want = int(r["after_unix_ns"]), int(r["next_unix_ns"])
        assert emt.next_quarterly(after, r["n"], r["iso_weekday"]) == want, r
        assert EMT(after).next_quarterly(r["n"], r["iso_weekday"]) == EMT(want), r


# ---------- beyond the vectors ----------

def test_spec_examples():
    """The worked examples in SPEC section 3a."""
    t = EMT.parse("2026@346")
    assert t.words("day") == "2026 day 346"
    assert t.words("quarter") == "the 11th Thursday of Q4 2026"
    assert t.words("year") == "the 50th Thursday of 2026"
    assert t.words("week") == "Thursday of week 50, 2026"
    assert t.words("display") == "Thursday · week 50 · Q4"
    assert EMT.parse("2026@367").words() == "leap Thursday 2026"
    assert EMT.parse_words("the 1st Thursday of Spring 2026").date() == "2026@094"
    assert EMT.parse_words("the 11th Thursday of Autumn 2026") == t
    for q, day in zip((1, 2, 3, 4), (14, 105, 196, 287)):  # every third Monday of the quarter
        for y in (1999, 2026, 2032):
            assert emt.nth_weekday_of_quarter(y, q, 3, 1) == day
    assert emt.nth_weekday_of_quarter(2026, 1, 13, 5) == emt.nth_weekday_of_quarter(2026, 1, -1, 5)


def test_labels_and_fields_agree_with_reference(ref):
    rng = random.Random(6)
    for _ in range(3000):
        y = rng.randrange(-3000, 12000)
        d = rng.randrange(emt.year_length(y))
        want = ref.labels(y, d)
        assert emt.labels(y, d)._asdict() == want
        for style in STYLES:
            assert emt.words(y, d, style) == ref.words(y, d, style)
        t = EMT.of(y, d)
        assert t.iso_week == t.week + 1 and t.iso_weekday == t.weekday + 1
        assert t.quarter_number == (None if t.leap_week else t.quarter + 1)


def test_parse_words_agrees_with_reference_on_mutations(ref):
    """Random edits of valid forms: accept and reject together with the reference."""
    rng = random.Random(66)
    alphabet = "0123456789 -,QthndrstWSFAay" + "".join(emt.WEEKDAY_NAMES)
    for _ in range(20000):
        y = rng.choice((2020, 2025, 2026, -1, 0, 9999, 10000, rng.randrange(-9999, 99999)))
        d = rng.randrange(emt.year_length(y))
        s = list(emt.words(y, d, rng.choice(("day", "quarter", "season", "year", "week"))))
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
            want = ref.parse_words(text)
        except ValueError:
            with pytest.raises(ParseError):
                emt.parse_words(text)
        else:
            assert emt.parse_words(text) == want, text


def test_recurrences_agree_with_reference(ref):
    rng = random.Random(7)
    for _ in range(3000):
        y = rng.randrange(-3000, 12000)
        n = rng.choice([i for i in range(-13, 14) if i])
        w = rng.randrange(1, 8)
        q = rng.randrange(1, 5)
        assert emt.nth_weekday_of_quarter(y, q, n, w) == ref.nth_weekday_of_quarter(y, q, n, w)
        weeks = emt.year_length(y) // 7
        ny = rng.choice([i for i in range(-weeks, weeks + 1) if i])
        assert emt.nth_weekday_of_year(y, ny, w) == ref.nth_weekday_of_year(y, ny, w)
        after = rng.randrange(-10**20, 10**20)
        assert emt.next_quarterly(after, n, w) == ref.next_quarterly(after, n, w)


@pytest.mark.parametrize("call", [
    lambda: emt.nth_weekday_of_quarter(2026, 0, 1, 1),
    lambda: emt.nth_weekday_of_quarter(2026, 5, 1, 1),
    lambda: emt.nth_weekday_of_quarter(2026, 1, 0, 1),
    lambda: emt.nth_weekday_of_quarter(2026, 1, 14, 1),
    lambda: emt.nth_weekday_of_quarter(2026, 1, -14, 1),
    lambda: emt.nth_weekday_of_quarter(2026, 1, 1, 0),
    lambda: emt.nth_weekday_of_quarter(2026, 1, 1, 8),
    lambda: emt.nth_weekday_of_year(2025, 53, 1),   # 2025 is a short year
    lambda: emt.nth_weekday_of_year(2026, 0, 1),
    lambda: emt.nth_weekday_of_year(2026, -54, 1),
    lambda: emt.labels(2025, 364),
    lambda: emt.words(2026, 346, "month"),
    lambda: EMT(0).next_quarterly(0, 1),
])
def test_out_of_range_raises(call):
    with pytest.raises(ValueError):
        call()


@pytest.mark.parametrize("call", [
    lambda: emt.nth_weekday_of_quarter(2026, 1, 1.0, 1),
    lambda: emt.nth_weekday_of_quarter(2026, True, 1, 1),
    lambda: emt.nth_weekday_of_year(2026, 1, 1.5),
    lambda: emt.next_quarterly(1.5, 1, 1),
    lambda: emt.labels(2026.0, 1),
    lambda: emt.parse_words(b"2026 day 346"),
    lambda: emt.ordinal(1.0),
])
def test_floats_and_bytes_are_type_errors(call):
    with pytest.raises(TypeError):
        call()


def test_labels_type_is_public():
    lab = EMT.parse("2026@365").labels
    assert isinstance(lab, Labels)
    assert lab.quarter_number is None and lab.week_of_quarter is None and lab.leap_week
    assert EMT.parse("2026@365").words("display") == "Tuesday · leap week"
