"""pydantic, SQLAlchemy, Jinja2 and the logging formatters. Each block is skipped when its
framework is not installed. Vector rows are read from vectors/vectors.json."""
import datetime as dt
import io
import json
import logging

import pytest

import earthmetrictime as emt
from earthmetrictime import EMT, Duration

T = EMT.parse("2026@346.534")
UTC = dt.timezone.utc
AWARE = dt.datetime(2026, 12, 10, 12, 48, 57, 600000, tzinfo=UTC)
STAMPS = ["2026@346.534", "2026@046.534", "2026@100.5"]
I64 = 2**63


# ---------------------------------------------------------------- pydantic

def test_pydantic_types(vectors):
    pydantic = pytest.importorskip("pydantic")
    from typing import Optional

    from earthmetrictime.pydantic import DURATION_PATTERN, STAMP_PATTERN, EMTDuration, EMTStamp

    class Event(pydantic.BaseModel):
        at: EMTStamp
        took: Optional[EMTDuration] = None

    e = Event(at="2026@346.534", took="62.5md")
    assert e.at == T and isinstance(e.at, EMT) and e.took == Duration.parse("62.5md")
    assert Event(at=T).at is T and Event(at=AWARE).at == T
    assert Event(at="2026emt346.534").at == T == Event(at="mjd61384.534").at
    assert Event(at=T, took=dt.timedelta(minutes=90)).took == Duration.of(millidays=62, microdays=500)
    assert e.model_dump() == {"at": T, "took": Duration.parse("62.5md")}          # python mode keeps values
    assert e.model_dump(mode="json") == {"at": "2026@346.534", "took": "0.0625d"}
    assert e.model_dump_json() == '{"at":"2026@346.534","took":"0.0625d"}'
    assert Event.model_validate_json(e.model_dump_json()) == e
    assert Event.model_validate_json('{"at":"2026@346.534"}').took is None

    for bad in ("someone@example.org", "2025@364", "2026@346.534 ", "", "2026-12-10T12:48:57Z", 5, None, 1.5):
        with pytest.raises(pydantic.ValidationError):
            Event(at=bad)
    with pytest.raises(pydantic.ValidationError):
        Event.model_validate_json('{"at": 1796906937}')
    with pytest.raises(pydantic.ValidationError):
        Event.model_validate_json('{"at": "2026-12-10T12:48:57Z"}')
    for bad in ("1 d", "5", "01d", 3):
        with pytest.raises(pydantic.ValidationError):
            Event(at=T, took=bad)

    schema = Event.model_json_schema()
    at = schema["properties"]["at"]
    assert at["type"] == "string" and at["format"] == "emt-stamp" and at["pattern"] == STAMP_PATTERN
    assert at["examples"] == ["2026@346.534"] and schema["required"] == ["at"]
    took = schema["properties"]["took"]["anyOf"][0]
    assert took["format"] == "emt-duration" and took["pattern"] == DURATION_PATTERN
    json.dumps(schema)

    # the published pattern accepts everything the validator accepts, and nothing malformed
    import re
    pattern, dpattern = re.compile(STAMP_PATTERN), re.compile(DURATION_PATTERN)
    for case in vectors["parse_ok"]:
        assert pattern.match(case["input"]), case["input"]
    structural = {"2025@364", "2026@371", "-0000@000", "02026@346", "mjd-0", "mjd-0.000", "mjd061384"}
    for text in vectors["parse_bad"]:
        if text not in structural and not text.endswith("\n"):
            assert not pattern.match(text), text
    for case in vectors["duration_ok"]:
        assert dpattern.match(case["input"])

    # every vector instant survives a JSON round trip exactly
    adapter = pydantic.TypeAdapter(EMTStamp)
    n = 0
    for row in vectors["instants"]:
        t = EMT(int(row["unix_ns"]))
        text = adapter.dump_json(t)
        assert adapter.validate_json(text) == t
        assert adapter.validate_python(row["stamp9"]).stamp(9) == row["stamp9"]
        n += 1
    assert n == 6576
    dur = pydantic.TypeAdapter(EMTDuration)
    for row in vectors["duration_roundtrip"]:
        d = Duration(int(row["ns"]))
        assert dur.validate_json(dur.dump_json(d)) == d


def test_pydantic_email_and_stamp_do_not_mix():
    pydantic = pytest.importorskip("pydantic")
    pytest.importorskip("email_validator")
    from earthmetrictime.pydantic import EMTStamp

    class Mail(pydantic.BaseModel):
        value: pydantic.EmailStr

    class Stamp(pydantic.BaseModel):
        value: EMTStamp

    for stamp in STAMPS:
        with pytest.raises(pydantic.ValidationError):
            Mail(value=stamp)
        assert Stamp(value=stamp).value == EMT.parse(stamp)
    with pytest.raises(pydantic.ValidationError):
        Stamp(value="someone@example.org")
    assert Mail(value="someone@example.org").value == "someone@example.org"


# ---------------------------------------------------------------- SQLAlchemy

def test_sqlalchemy_types(vectors):
    sa = pytest.importorskip("sqlalchemy")
    from sqlalchemy.orm import DeclarativeBase, Mapped, Session, mapped_column

    from earthmetrictime.sqlalchemy import EMTDateTime, EMTNanoseconds

    class Base(DeclarativeBase):
        pass

    class Event(Base):
        __tablename__ = "event"
        id: Mapped[int] = mapped_column(primary_key=True)
        seen: Mapped[EMT] = mapped_column(EMTDateTime)
        exact: Mapped[EMT] = mapped_column(EMTNanoseconds, nullable=True)

    engine = sa.create_engine("sqlite://")
    Base.metadata.create_all(engine)
    exact = EMT(T.unix_ns + 123_456_789)
    with Session(engine) as s:
        s.add_all([
            Event(id=1, seen=exact, exact=exact),
            Event(id=2, seen=AWARE + dt.timedelta(days=30)),        # datetime accepted
            Event(id=3, seen="2027@000", exact="2027@000"),         # EMT text accepted
            Event(id=4, seen=dt.datetime(2026, 1, 1)),              # naive = UTC
        ])
        s.commit()
    with Session(engine) as s:
        e = s.get(Event, 1)
        assert isinstance(e.seen, EMT) and e.exact == exact          # nanoseconds kept
        assert e.seen.unix_ns == exact.unix_ns - exact.unix_ns % 1000   # microseconds, floored
        assert s.get(Event, 2).exact is None
        assert s.get(Event, 4).seen == EMT.from_iso("2026-01-01")
        later = s.scalars(sa.select(Event.id).where(Event.seen >= EMT.parse("2026@346.6")).order_by(Event.seen)).all()
        assert later == [3, 2]          # 2027@000 is 4 January 2027, before 9 January
        assert s.scalars(sa.select(Event.id).where(Event.exact == exact)).all() == [1]
        assert s.scalars(sa.select(Event.id).order_by(Event.seen)).all() == [4, 1, 3, 2]
        # what is stored is an ordinary UTC timestamp / integer that other tools can read
        raw = s.execute(sa.text("select seen, exact from event where id = 1")).one()
        assert str(raw[0]).startswith("2026-12-10 12:48:57.723456") and raw[1] == exact.unix_ns
    assert EMTDateTime().python_type is EMT
    literal = sa.select(sa.literal(T, EMTNanoseconds)).compile(compile_kwargs={"literal_binds": True})
    assert str(T.unix_ns) in str(literal)
    with pytest.raises(OverflowError):
        EMTNanoseconds().process_bind_param(EMT.parse("9999@000"), None)

    # vectors through both column types
    rows = [r for r in vectors["instants"] if -I64 <= int(r["unix_ns"]) < I64]
    assert len(rows) == 5297
    with Session(engine) as s:
        s.execute(sa.delete(Event))
        s.add_all([Event(id=i, seen=EMT(int(r["unix_ns"])), exact=EMT(int(r["unix_ns"]))) for i, r in enumerate(rows)])
        s.commit()
        got = {e.id: e for e in s.scalars(sa.select(Event))}
        for i, r in enumerate(rows):
            ns = int(r["unix_ns"])
            assert got[i].exact.unix_ns == ns and got[i].exact.stamp(9) == r["stamp9"]
            assert got[i].seen.unix_ns == ns - ns % 1000 and got[i].seen.stamp(5) == r["stamp5"]


# ---------------------------------------------------------------- Jinja2

def test_jinja2_filters(vectors):
    jinja2 = pytest.importorskip("jinja2")
    import earthmetrictime.jinja2 as emt_jinja2

    env = emt_jinja2.install(jinja2.Environment(autoescape=True))
    assert set(emt_jinja2.FILTERS) <= set(env.filters)
    render = lambda src, **ctx: env.from_string(src).render(**ctx)  # noqa: E731
    assert render("{{ w|emt }}", w=AWARE) == "2026@346.53400"
    assert render("{{ w|emt(3) }} {{ w|emt_time }} {{ w|emt_time(5) }} {{ w|emt_date }} {{ w|emt_short }}", w=AWARE) == \
        "2026@346.534 534emt 534.00emt 2026@346 @346.534"
    assert render("{{ w|emt_spoken }}", w=T) == "five thirty-four E M T"
    assert render("{{ w|emt_words }} / {{ w|emt_words('year') }}", w=AWARE) == \
        "the 11th Thursday of Q4 2026 / the 50th Thursday of 2026"
    assert render("{{ w|emt_words('display') }}", w=dt.date(2027, 1, 1)) == "Friday · leap week"
    assert render("{{ w|emt_words('moon') }}", w=AWARE) == "moon 13, day 11, 2026"
    from earthmetrictime import Duration
    assert render("{{ a|emt_duration_words }}|{{ b|emt_duration_words('cd', 'formal', 2) }}|{{ c|emt_duration_words }}",
                  a=Duration.parse("2cd"), b=dt.timedelta(minutes=30), c="1dd") == "2 centi|2.08 centidays|1 deci"
    for row in vectors["words"][::11]:
        t = EMT.of(row["week_year"], int(row["day"][-3:]))
        assert render("{{ t|emt_words('season') }}|{{ t|emt_words('week') }}", t=t) == f"{row['season']}|{row['week']}"
    assert render("{{ w|emt(3) }}", w="2026-12-10T12:48:57.6Z") == "2026@346.534"
    assert render("{{ w|emt(0) }}", w=dt.date(2027, 1, 1)) == "2026@368"
    assert render("{{ w|emt_html(3) }}", w=AWARE) == '<time datetime="2026-12-10T12:48:57.600Z">2026@346.534</time>'
    assert render("{{ w|emt(3) }}", w=dt.datetime(2026, 12, 10, 12, 48, 57, 600000)) == "2026@346.534"   # naive = UTC
    with pytest.raises(ValueError):
        render("{{ w|emt }}", w="not a time")
    for row in vectors["instants"][::37]:
        t = EMT(int(row["unix_ns"]))
        assert render("{{ t|emt(9) }}|{{ t|emt_time(5) }}|{{ t|emt_date }}", t=t) == \
            f"{row['stamp9']}|{row['time5']}|{row['date']}"


# ---------------------------------------------------------------- logging

def _record(created, msg="started", **extra):
    record = logging.LogRecord("app", logging.INFO, __file__, 1, msg, (), None)
    record.created = created
    for key, value in extra.items():
        setattr(record, key, value)
    return record


def test_logging_formatter_keeps_iso_primary_and_adds_the_stamp():
    """SPEC 4.3: machine logs stay on ISO 8601 UTC; the stamp is an additional field."""
    import earthmetrictime.logging as emt_logging

    line = emt_logging.EMTFormatter().format(_record(1796906937.6))
    assert line == "2026-12-10T12:48:57.600Z emt=2026@346.53400 INFO app started"
    assert line.split()[0].endswith("Z") and emt.is_stamp(line.split()[1][4:])
    custom = emt_logging.EMTFormatter("%(emt)s | %(asctime)s | %(message)s", precision=3, iso_precision=0)
    assert custom.format(_record(1796906937.6)) == "2026@346.534 | 2026-12-10T12:48:57Z | started"
    assert emt_logging.EMTFormatter().format(_record(1798761600.0)).startswith("2027-01-01T00:00:00.000Z emt=2026@368.00000")

    stream = io.StringIO()
    handler = logging.StreamHandler(stream)
    handler.setFormatter(emt_logging.EMTFormatter())
    log = logging.getLogger("emt-formatter-test")
    log.propagate = False
    log.addHandler(handler)
    log.warning("live %s", "record")
    iso, stamp, level, name, *message = stream.getvalue().split()
    assert EMT.from_iso(iso).stamp(3) == stamp[4:][:12] or abs((EMT.from_iso(iso) - EMT.parse(stamp[4:])).ns) < 2 * 10**9
    assert (level, name, message) == ("WARNING", "emt-formatter-test", ["live", "record"])
    assert abs((EMT.from_iso(iso) - EMT.now()).ns) < 5 * 10**9


def test_logging_json_formatter():
    import earthmetrictime.logging as emt_logging

    f = emt_logging.EMTJsonFormatter(fields=("request_id",))
    out = json.loads(f.format(_record(1796906937.6, request_id="r-1", other="x")))
    assert out == {"time": "2026-12-10T12:48:57.600000Z", "emt": "2026@346.53400", "level": "INFO",
                   "logger": "app", "message": "started", "request_id": "r-1"}
    assert list(out)[:2] == ["time", "emt"]           # ISO first, the stamp beside it
    try:
        raise RuntimeError("boom")
    except RuntimeError:
        import sys
        rec = _record(0.0)
        rec.exc_info = sys.exc_info()
    assert "RuntimeError: boom" in json.loads(emt_logging.EMTJsonFormatter().format(rec))["exception"]


def test_log_scrubber_hazard_is_why_the_stamp_is_a_separate_field():
    """A typical e-mail-redacting scrubber deletes a bare stamp; the ISO timestamp survives."""
    import re

    import earthmetrictime.logging as emt_logging

    scrub = lambda text: re.sub(r"[\w.+-]+@[\w-]+(\.[\w-]+)+", "[redacted]", text)  # noqa: E731
    line = emt_logging.EMTFormatter().format(_record(1796906937.6))
    scrubbed = scrub(line)
    assert "2026@346" not in scrubbed and scrubbed.startswith("2026-12-10T12:48:57.600Z emt=[redacted]")
