"""NumPy adapter against the full vectors. datetime64 is a 64-bit count, so each unit can hold
only part of the vectors' -5000..20000 span; rows that do not fit are skipped and counted."""
import random

import pytest

np = pytest.importorskip("numpy")

import earthmetrictime as emt  # noqa: E402
import earthmetrictime.numpy as emt_np  # noqa: E402
from earthmetrictime import EMT  # noqa: E402

I64 = 2**63
FIELDS = ("week_year", "day", "ns_of_day", "weekday", "week", "quarter", "leap_week",
          "long_year", "mjd_day")
#: unit -> rows of the 6576 that fit in int64 at that unit (rows are then tested to that resolution)
EXPECTED_ROWS = {"ns": 5297, "us": 6576, "ms": 6576, "s": 6576}


def _rows(vectors, unit):
    per = {"ns": 1, "us": 10**3, "ms": 10**6, "s": 10**9}[unit]
    rows, ints = [], []
    for row in vectors["instants"]:
        n = int(row["unix_ns"]) // per
        if -I64 < n < I64:
            rows.append((n * per, row))
            ints.append(n)
    return rows, np.array(ints, dtype="int64").astype(f"datetime64[{unit}]")


@pytest.mark.parametrize("unit", ["ns", "us", "ms", "s"])
def test_vectors_vectorised(vectors, unit):
    rows, arr = _rows(vectors, unit)
    assert len(rows) == EXPECTED_ROWS[unit]
    got = emt_np.fields(arr)
    exact = unit == "ns"
    for name in FIELDS:
        if name == "ns_of_day" and not exact:
            want = [ns % emt.NS_PER_DAY for ns, _ in rows]
        else:
            want = [int(row[name]) for _, row in rows]
        assert got[name].tolist() == want, name
        assert getattr(emt_np, name)(arr).tolist() == want, name
    assert got["leap_week"].dtype == bool and got["week_year"].dtype == np.int64
    # date-level forms are exact at every unit
    assert emt_np.format_date(arr).tolist() == [row["date"] for _, row in rows]
    assert emt_np.format_mjd(arr, 0).tolist() == [row["mjd0"] for _, row in rows]
    if exact:
        for key, fn, p in (
            ("stamp3", emt_np.format_stamp, 3), ("stamp5", emt_np.format_stamp, 5),
            ("stamp9", emt_np.format_stamp, 9), ("restricted3", emt_np.format_restricted, 3),
            ("url3", emt_np.format_url, 3), ("short3", emt_np.format_short, 3),
            ("time3", emt_np.format_time, 3), ("time5", emt_np.format_time, 5),
            ("clock3", emt_np.format_clock, 3), ("clock5", emt_np.format_clock, 5),
            ("mjd3", emt_np.format_mjd, 3), ("mjd5", emt_np.format_mjd, 5),
        ):
            assert fn(arr, p).tolist() == [row[key] for _, row in rows], key
    else:  # coarser units: compare with the scalar core on the floored instant
        for fn, core, p in ((emt_np.format_stamp, emt.format_stamp, 5),
                            (emt_np.format_mjd, emt.format_mjd, 5),
                            (emt_np.format_time, emt.format_time, 5),
                            (emt_np.format_restricted, emt.format_restricted, 3),
                            (emt_np.format_url, emt.format_url, 3),
                            (emt_np.format_short, emt.format_short, 3),
                            (emt_np.format_clock, emt.format_clock, 3)):
            assert fn(arr, p).tolist() == [core(ns, p) for ns, _ in rows], fn.__name__


def test_scalars_every_vector_that_fits(vectors):
    n = 0
    for row in vectors["instants"]:
        ns = int(row["unix_ns"])
        if -I64 < ns < I64:
            d64 = emt_np.to_datetime64(EMT(ns))
            assert d64.dtype == np.dtype("datetime64[ns]")
            assert emt_np.from_datetime64(d64).unix_ns == ns == EMT.from_any(d64).unix_ns
            n += 1
        else:
            with pytest.raises(OverflowError):
                emt_np.to_datetime64(EMT(ns))
        us = emt_np.to_datetime64(EMT(ns), "us")
        assert emt_np.from_datetime64(us).unix_ns == ns - ns % 1000
    assert n == 5297


def test_every_precision_matches_core():
    rng = random.Random(11)
    ints = [rng.randint(-I64 + 1, I64 - 1) for _ in range(3000)] + [0, -1, 1, -emt.NS_PER_DAY]
    arr = np.array(ints, dtype="int64").astype("datetime64[ns]")
    for p in range(0, 19):
        assert emt_np.format_stamp(arr, p).tolist() == [emt.format_stamp(n, p) for n in ints]
        assert emt_np.format_mjd(arr, p).tolist() == [emt.format_mjd(n, p) for n in ints]
        assert emt_np.format_short(arr, p).tolist() == [emt.format_short(n, p) for n in ints]
        if p >= 1:
            assert emt_np.format_clock(arr, p).tolist() == [emt.format_clock(n, p) for n in ints]
        if p >= 3:
            assert emt_np.format_time(arr, p).tolist() == [emt.format_time(n, p) for n in ints]


def test_negative_mjd_and_wide_years():
    arr = np.array(["1858-11-16T06:00", "1858-11-15T00:00", "1858-11-17", "-4981-06-01", "12000-01-01"],
                   dtype="datetime64[s]")
    ns = [emt.parse_iso(s) for s in ("1858-11-16T06:00", "1858-11-15", "1858-11-17", "-4981-06-01", "+12000-01-01")]
    assert emt_np.format_mjd(arr, 3).tolist()[:3] == ["mjd-0.750", "mjd-2.000", "mjd0.000"]
    assert emt_np.format_mjd(arr, 3).tolist() == [emt.format_mjd(n, 3) for n in ns]
    assert emt_np.format_stamp(arr, 3).tolist() == [emt.format_stamp(n, 3) for n in ns]
    assert emt_np.format_stamp(arr, 0).tolist()[3:] == [emt.format_date(ns[3]), emt.format_date(ns[4])]


def test_other_units_shapes_and_errors():
    days = np.array(["2026-12-10", "2027-01-01"], dtype="datetime64[D]")
    assert emt_np.format_stamp(days, 3).tolist() == ["2026@346.000", "2026@368.000"]
    assert emt_np.format_date(np.array(["2027-01"], dtype="datetime64[M]")).tolist() == ["2026@368"]
    hours = np.array(["2026-12-10T12", "1969-12-31T18"], dtype="datetime64[h]")
    assert emt_np.format_stamp(hours, 2).tolist() == ["2026@346.50", "1970@002.75"]
    grid = np.array([["2026-12-10", "2026-12-11"], ["2026-12-12", "2026-12-13"]], dtype="datetime64[s]")
    assert emt_np.day(grid).tolist() == [[346, 347], [348, 349]]
    assert emt_np.format_date(grid).shape == (2, 2)
    empty = np.array([], dtype="datetime64[ns]")
    assert emt_np.format_stamp(empty).shape == (0,) and emt_np.week_year(empty).shape == (0,)
    with pytest.raises(ValueError):
        emt_np.week_year(np.array(["NaT"], dtype="datetime64[ns]"))
    with pytest.raises(ValueError):
        emt_np.from_datetime64(np.datetime64("NaT", "ns"))
    with pytest.raises(TypeError):
        emt_np.week_year(np.array([1, 2, 3]))
    with pytest.raises(TypeError):
        emt_np.week_year(np.array([0.5]))
    with pytest.raises(ValueError):
        emt_np.format_time(days, 2)
    with pytest.raises(ValueError):
        emt_np.format_stamp(days, 19)
    assert emt_np.from_datetime64(np.datetime64("2027-01-01")).stamp(0) == "2026@368"
    assert emt_np.from_datetime64(np.datetime64("1969-12-31T23:59:59.5")).unix_ns == -500_000_000


def test_parse_and_from_fields(vectors):
    ok = [c for c in vectors["parse_ok"] if -I64 < int(c["unix_ns"]) < I64]
    out = emt_np.parse([c["input"] for c in ok])
    assert out.dtype == np.dtype("datetime64[ns]")
    assert out.view("int64").tolist() == [int(c["unix_ns"]) for c in ok]
    for text in vectors["parse_bad"]:
        with pytest.raises(ValueError):
            emt_np.parse([text])
    coerced = emt_np.parse(vectors["parse_bad"] + ["2026@346"], errors="coerce")
    assert np.isnat(coerced[:-1]).all() and not np.isnat(coerced[-1])
    with pytest.raises(OverflowError):
        emt_np.parse(["9999@000"])
    assert np.isnat(emt_np.parse(["9999@000", None], errors="coerce")).all()
    rows, arr = _rows(vectors, "ns")
    f = emt_np.fields(arr)
    back = emt_np.from_fields(f["week_year"], f["day"], f["ns_of_day"])
    assert (back == arr).all()
    with pytest.raises(ValueError):
        emt_np.from_fields([2025], [364])
    with pytest.raises(ValueError):
        emt_np.from_fields([2026], [0], [emt.NS_PER_DAY])
    with pytest.raises(OverflowError):
        emt_np.from_fields([9999], [0])


def test_bulk_parse_path_equals_scalar_parser(vectors):
    """The same-length fast path must be indistinguishable from the strict scalar parser:
    same values on valid columns, same rejection on any column containing a bad string."""
    rng = random.Random(21)
    ints = [rng.randint(-(2**62), 2**62) for _ in range(5000)] + [0, -1, 1]
    for p in list(range(0, 13)) + [18]:
        texts = [emt.format_stamp(n, p) for n in ints]
        want = [emt.parse(t) for t in texts]
        got = emt_np.parse(texts)
        assert got.view("int64").tolist() == want, p
        assert emt_np._parse_uniform_stamps(np.asarray(texts, dtype=object)) is not None or p > 11
    base = [emt.format_stamp(n, 3) for n in ints[:200]]
    assert emt_np._parse_uniform_stamps(np.asarray(base, dtype=object)) is not None
    alphabet = "0123456789@.-+ emtMJDjd%Z\n\x00٣３"
    rejected = 0
    for trial in range(1500):
        col = list(base)
        i = rng.randrange(len(col))
        chars = list(col[i])
        k = rng.randrange(len(chars))
        chars[k] = rng.choice(alphabet)
        col[i] = "".join(chars)
        try:
            want = emt.parse(col[i])
        except ValueError:
            rejected += 1
            with pytest.raises(ValueError):
                emt_np.parse(col)
            coerced = emt_np.parse(col, errors="coerce")
            assert np.isnat(coerced[i]) and not np.isnat(np.delete(coerced, i)).any()
        else:
            if -I64 < want < I64:
                assert emt_np.parse(col).view("int64")[i] == want
            else:   # a valid stamp, but outside what datetime64[ns] can hold
                with pytest.raises(OverflowError):
                    emt_np.parse(col)
                assert np.isnat(emt_np.parse(col, errors="coerce")[i])
    assert rejected > 1000
    # things that must not take the fast path by accident
    for bad in ("2025@364.000", "2026@371.000", "1600@000.000", "2026@346.53\x00", "2026＠346.534"):
        col = base[:100] + [bad]
        with pytest.raises((ValueError, OverflowError)):
            emt_np.parse(col)
    assert np.isnat(emt_np.parse(base[:100] + [None], errors="coerce")[-1])
    assert np.isnat(emt_np.parse(base[:100] + [b"2026@346.534"], errors="coerce")[-1])
    mixed = base[:100] + ["mjd61384.534", "2026emt346.534", "2026@346"]
    assert emt_np.parse(mixed).view("int64").tolist() == [emt.parse(t) for t in mixed]
