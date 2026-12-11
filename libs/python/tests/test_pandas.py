"""pandas adapter: Timestamp scalars, vectorised Series / DatetimeIndex, the .emt accessor."""
import datetime as dt

import pytest

np = pytest.importorskip("numpy")
pd = pytest.importorskip("pandas")

import earthmetrictime as emt  # noqa: E402
import earthmetrictime.pandas as emt_pd  # noqa: E402
from earthmetrictime import EMT  # noqa: E402

I64 = 2**63
FIELDS = ("week_year", "day", "ns_of_day", "weekday", "week", "quarter", "leap_week",
          "long_year", "mjd_day")


@pytest.fixture(scope="module")
def fit(vectors):
    """The 5297 vector rows that a nanosecond Timestamp can hold (1677-2262)."""
    rows = [r for r in vectors["instants"] if -I64 < int(r["unix_ns"]) < I64]
    assert len(rows) == 5297
    return rows


def _series(rows, tz="UTC"):
    idx = pd.DatetimeIndex(np.array([int(r["unix_ns"]) for r in rows], dtype="int64").astype("datetime64[ns]"))
    return pd.Series(idx.tz_localize("UTC").tz_convert(tz) if tz else idx)


@pytest.mark.parametrize("tz", ["UTC", "Asia/Kolkata", "America/St_Johns", None])
def test_vectors_through_series_accessor(fit, tz):
    """Every representable vector row, field for field and form for form, in several zones:
    the zone must make no difference (naive is UTC)."""
    s = _series(fit, tz)
    for name in FIELDS:
        want = [int(r[name]) for r in fit]
        assert getattr(s.emt, name).tolist() == want, name
    frame = s.emt.fields()
    assert list(frame.columns) == list(FIELDS) and len(frame) == len(fit)
    assert frame["day"].tolist() == [r["day"] for r in fit]
    assert "year" not in frame.columns and not hasattr(s.emt, "year")
    for key, got in (
        ("date", s.emt.date()), ("stamp3", s.emt.stamp(3)), ("stamp5", s.emt.stamp()),
        ("stamp9", s.emt.stamp(9)), ("restricted3", s.emt.restricted(3)), ("url3", s.emt.url(3)),
        ("short3", s.emt.short()), ("time3", s.emt.time()), ("time5", s.emt.time(5)),
        ("clock3", s.emt.clock()), ("clock5", s.emt.clock(5)), ("mjd0", s.emt.mjd(0)),
        ("mjd3", s.emt.mjd(3)), ("mjd5", s.emt.mjd()),
    ):
        assert got.tolist() == [r[key] for r in fit], key


def test_vectors_through_index_accessor_and_functions(fit):
    idx = pd.DatetimeIndex(_series(fit), name="when")
    out = idx.emt.stamp()
    assert isinstance(out, pd.Index) and out.name == "when"
    assert out.tolist() == [r["stamp5"] for r in fit]
    assert idx.emt.week_year.tolist() == [r["week_year"] for r in fit]
    assert emt_pd.stamps(idx, 3).tolist() == [r["stamp3"] for r in fit]
    assert emt_pd.stamps(_series(fit), 3).tolist() == [r["stamp3"] for r in fit]
    assert emt_pd.fields(idx)["mjd_day"].tolist() == [r["mjd_day"] for r in fit]


def test_vectors_timestamp_scalars(fit):
    for r in fit:
        ns = int(r["unix_ns"])
        ts = emt_pd.to_timestamp(EMT(ns))
        assert ts.value == ns and str(ts.tz) == "UTC"
        assert emt_pd.from_timestamp(ts).unix_ns == ns == EMT.from_any(ts).unix_ns
        # EMT.from_datetime would silently drop the nanoseconds of a Timestamp; from_any must not
        assert emt_pd.from_timestamp(ts.tz_convert("Asia/Tokyo")).unix_ns == ns
        assert emt_pd.from_timestamp(ts.tz_localize(None)).unix_ns == ns


def test_timestamp_units_and_errors():
    if hasattr(pd.Timestamp, "as_unit"):
        for unit, lost in (("s", 10**9), ("ms", 10**6), ("us", 10**3)):
            ts = pd.Timestamp("2026-12-10T12:49:07.968123456Z").as_unit(unit)
            assert emt_pd.from_timestamp(ts).unix_ns == 1796906947968123456 // lost * lost
        far = pd.Timestamp("9999-12-31").as_unit("s")
        assert emt_pd.from_timestamp(far).to_iso(0) == "9999-12-31T00:00:00Z"
    with pytest.raises(ValueError):
        emt_pd.from_timestamp(pd.NaT)
    with pytest.raises(OverflowError):
        emt_pd.to_timestamp(EMT.parse("9999@000"))
    assert emt_pd.from_timestamp(dt.datetime(2027, 1, 1)).stamp(0) == "2026@368"


def test_index_name_and_alignment_are_kept():
    s = pd.Series(pd.to_datetime(["2026-12-10T12:48:57.6Z", "2027-01-01T00:00:00.0Z"]),
                  index=["a", "b"], name="seen")
    out = s.emt.stamp(3)
    assert out.index.tolist() == ["a", "b"] and out.name == "seen"
    assert out.tolist() == ["2026@346.534", "2026@368.000"]
    assert s.emt.fields().index.tolist() == ["a", "b"]
    df = pd.DataFrame({"seen": s})
    df["emt"] = df["seen"].emt.stamp(3)
    df["week_year"] = df["seen"].emt.week_year
    assert df.loc["b", "emt"] == "2026@368.000" and df.loc["b", "week_year"] == 2026
    assert df["seen"].dt.year.loc["b"] == 2027          # the hazard the naming rule exists for


def test_missing_values():
    s = pd.Series(pd.to_datetime(["2026-12-10T12:48:57.6Z", None, "2027-01-01T00:00:00.0Z"]))
    stamps = s.emt.stamp(3)
    assert stamps[0] == "2026@346.534" and stamps[2] == "2026@368.000" and pd.isna(stamps[1])
    wy = s.emt.week_year
    assert str(wy.dtype) == "Int64" and wy[0] == 2026 and pd.isna(wy[1])   # never float
    lw = s.emt.leap_week
    assert str(lw.dtype) == "boolean" and bool(lw[2]) is True and pd.isna(lw[1])
    assert s.emt.fields()["day"].tolist()[::2] == [346, 368]
    whole = pd.Series(pd.to_datetime(["2026-12-10T00:00:00Z"]))
    assert whole.emt.week_year.dtype == np.int64 and whole.emt.leap_week.dtype == bool


def test_other_resolutions_and_object_input():
    base = pd.Series(pd.to_datetime(["2026-12-10T12:48:57.6Z", "1969-12-31T23:59:59.999Z"]))
    if hasattr(base.dt, "as_unit"):
        for unit, want in (("s", ["2026@346.53399", "1970@002.99998"]),
                           ("ms", ["2026@346.53400", "1970@002.99999"]),
                           ("us", ["2026@346.53400", "1970@002.99999"]),
                           ("ns", ["2026@346.53400", "1970@002.99999"])):
            assert base.dt.as_unit(unit).emt.stamp(5).tolist() == want, unit   # 's' has dropped the fraction
        far = pd.Series(pd.DatetimeIndex(np.array(["9999-12-31", "0001-01-01"], dtype="datetime64[s]")))
        assert far.emt.date().tolist() == ["9999@361", "0001@000"]
    objs = pd.Series([dt.datetime(2026, 12, 10, 12, 48, 57, 600000, tzinfo=dt.timezone.utc),
                      dt.datetime(2027, 1, 1)])
    assert objs.emt.stamp(3).tolist() == ["2026@346.534", "2026@368.000"]
    assert emt_pd.stamps(["2026-12-10T12:48:57.6Z"], 3).tolist() == ["2026@346.534"]
    assert pd.Series([], dtype="datetime64[ns]").emt.stamp().tolist() == []


def test_parse(vectors):
    ok = [c for c in vectors["parse_ok"] if -I64 < int(c["unix_ns"]) < I64]
    s = pd.Series([c["input"] for c in ok], name="stamp")
    out = s.emt.parse()
    assert str(out.dtype) == "datetime64[ns, UTC]" and out.name == "stamp"
    assert [int(t.value) for t in out] == [int(c["unix_ns"]) for c in ok]
    assert out.emt.stamp(9).emt.parse().emt.stamp(9).tolist() == out.emt.stamp(9).tolist()
    for text in vectors["parse_bad"]:
        with pytest.raises(ValueError):
            pd.Series([text]).emt.parse()
    coerced = pd.Series(vectors["parse_bad"] + ["2026@346.534", None]).emt.parse(errors="coerce")
    assert coerced.isna().sum() == len(vectors["parse_bad"]) + 1
    assert coerced.iloc[-2] == pd.Timestamp("2026-12-10T12:48:57.6Z")
    with_missing = pd.Series(["2026@346.534", None]).emt.parse()
    assert with_missing.isna().tolist() == [False, True]
    idx = emt_pd.parse(["2026@346", "mjd61384.5"])
    assert isinstance(idx, pd.DatetimeIndex) and idx[1] == pd.Timestamp("2026-12-10T12:00:00Z")
    with pytest.raises(OverflowError):
        emt_pd.parse(["9999@000"])


def test_from_fields_round_trip(fit):
    s = _series(fit)
    f = s.emt.fields()
    back = emt_pd.from_fields(f["week_year"], f["day"], f["ns_of_day"])
    assert (back == pd.DatetimeIndex(s)).all()


def test_vectorised_path_is_fast():
    """A million timestamps: stamps in well under the time a Python loop would take.
    The bound is deliberately loose (shared machine); STATUS.md records measured figures."""
    import time
    rng = np.random.default_rng(0)
    ns = rng.integers(0, 4 * 10**18, size=1_000_000, dtype=np.int64)
    s = pd.Series(pd.DatetimeIndex(ns.astype("datetime64[ns]")).tz_localize("UTC"))
    t0 = time.perf_counter()
    out = s.emt.stamp()
    wy = s.emt.week_year
    elapsed = time.perf_counter() - t0
    for i in (0, 1, 999_999):
        assert out.iloc[i] == emt.format_stamp(int(ns[i])) and wy.iloc[i] == emt.from_unix_ns(int(ns[i])).week_year
    assert elapsed < 10.0


def test_display_labels_and_words(fit, vectors):
    """SPEC 3a through the accessor: the 1-based labels and every words style, checked against
    the scalar core on every representable vector instant, and on the words vectors' days."""
    s = _series(fit)
    labels = [EMT(int(r["unix_ns"])).labels for r in fit]
    for name in ("iso_week", "iso_weekday", "quarter_number", "week_of_quarter", "moon", "day_of_moon",
                 "weekday_name"):
        got = getattr(s.emt, name).tolist()
        assert [None if g is pd.NA else g for g in got] == [getattr(lab, name) for lab in labels], name
    assert s.emt.quarter_number.dtype == "Int64" and s.emt.week_of_quarter.dtype == "Int64"
    assert s.emt.moon.dtype == "Int64" and s.emt.day_of_moon.dtype == "Int64"
    for style in emt.WORD_STYLES:
        assert s.emt.words(style).tolist() == [EMT(int(r["unix_ns"])).words(style) for r in fit], style
    days = pd.Series([pd.Timestamp(EMT.of(r["week_year"], int(r["day"][-3:])).unix_ns, tz="UTC")
                      for r in vectors["words"] if 1677 < r["week_year"] < 2262])
    rows = [r for r in vectors["words"] if 1677 < r["week_year"] < 2262]
    assert days.emt.words("season").tolist() == [r["season"] for r in rows]
    with_nat = pd.Series(pd.to_datetime(["2026-12-10T00:00:00.0Z", None], utc=True))
    assert with_nat.emt.quarter_number.tolist()[0] == 4 and with_nat.emt.quarter_number.isna().tolist()[1]
    assert with_nat.emt.words().isna().tolist() == [False, True]
    with pytest.raises(ValueError):
        s.emt.words("month")
