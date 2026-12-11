# earthmetrictime (Python)

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This package
converts between that and everything Python already has (`datetime`, `time.time_ns`, NumPy,
pandas, Arrow, Pendulum, dateutil), exactly, in integer nanoseconds.

The core is standard-library only, fully typed, Python 3.9+. Specification: <https://earthmetrictime.org>.

## Install

**Not yet published to PyPI.** Once it is, this is the command:

```
pip install earthmetrictime              # core, no dependencies
pip install "earthmetrictime[pandas]"    # one integration; or [all] for every one
```

Until then, install from a checkout of <https://github.com/wrodenbusch/metric-time>:

```
pip install ./libs/python
```

Extras: `numpy`, `pandas`, `arrow`, `pendulum`, `dateutil`, `pydantic`, `django`, `drf`,
`sqlalchemy`, `jinja2`, and `all` (every one of them).

## Five lines

```pycon
>>> import earthmetrictime as emt
>>> emt.now().stamp(3)                                   # doctest: +SKIP
'2026@346.534'
>>> t = emt.EMT.from_iso("2026-12-10T12:48:57.6Z")       # or from_datetime, from_any, parse ...
>>> t.stamp(3), t.time(), t.date(), t.week_year, t.day, t.weekday
('2026@346.534', '534emt', '2026@346', 2026, 346, 3)
>>> emt.EMT.parse("2026@346.534").to_datetime()
datetime.datetime(2026, 12, 10, 12, 48, 57, 600000, tzinfo=datetime.timezone.utc)
>>> t.words(), t.words("display")                         # SPEC 3a: dates in words
('the 11th Thursday of Q4 2026', 'Thursday · week 50 · Q4')
```

## `week_year` is not the calendar year

The year in a stamp is the ISO 8601 week-numbering year. Around most New Years it differs from the
Gregorian year, so **nothing in this package is called `year`**; the field is `week_year`.
Convert through the instant, never by copying the number.

```pycon
>>> import datetime as dt
>>> new_year = dt.datetime(2027, 1, 1, tzinfo=dt.timezone.utc)
>>> emt.EMT.from_datetime(new_year).stamp(3)             # 1 January 2027 is still week-year 2026
'2026@368.000'
>>> emt.EMT.from_datetime(new_year).week_year, new_year.year
(2026, 2027)
>>> hasattr(emt.EMT, "year")
False
```

## Weeks, quarters and dates in words

A day number is a measurement (days elapsed), so it counts from 0. Weeks, weekdays and quarters
are *labels*, and like every calendar's labels they are displayed counting from 1. The instant
has both:

| For arithmetic (from 0) | For display (from 1) |
|---|---|
| `weekday` 0–6, 0 = Monday | `iso_weekday` 1–7, 1 = Monday; `weekday_name` |
| `week` 0–52 | `iso_week` 1–53 (the ISO 8601 week number) |
| `quarter` 0–3, 4 = the leap week | `quarter_number` 1–4, `week_of_quarter` 1–13; both `None` in the leap week |
| `day` 0–370 | `moon` 1–13, `day_of_moon` 1–28: optional four-week moons; both `None` in the leap week |

The leap week (days 364–370 of a long year) belongs to no quarter and no moon; it is "the leap
week". Quarters are the primary division; moons are an alternative month-sized label that always
begins on a Monday. There are no Gregorian months in EMT; show the Gregorian date alongside if
you need it, converted through the instant (`t.to_date()`).

```pycon
>>> t = emt.EMT.parse("2026@346.534")
>>> t.weekday, t.week, t.quarter                       # arithmetic
(3, 49, 3)
>>> t.weekday_name, t.iso_week, t.quarter_number, t.week_of_quarter
('Thursday', 50, 4, 11)
>>> t.words("display")                                 # what a screen shows
'Thursday · week 50 · Q4'
>>> [t.words(style) for style in ("day", "quarter", "season", "year", "week")]
['2026 day 346', 'the 11th Thursday of Q4 2026', 'the 11th Thursday of Fall 2026', 'the 50th Thursday of 2026', 'Thursday of week 50, 2026']
>>> emt.EMT.parse("2026@367").words(), emt.EMT.parse("2026@367").quarter_number
('leap Thursday 2026', None)
>>> t.moon, t.day_of_moon, t.words("moon")             # moons
(13, 11, 'moon 13, day 11, 2026')
```

Reading them back is strict: exactly these forms, with the right casing, spacing and ordinal
suffix ("Autumn" is accepted as well as "Fall"). Free-form text is out of scope.

```pycon
>>> emt.EMT.parse_words("the 1st Thursday of Spring 2026").date()
'2026@094'
>>> emt.parse_words("Thursday of week 50, 2026")       # -> (week_year, day)
(2026, 346)
>>> emt.parse_words("moon 4, day 11, 2026")
(2026, 94)
>>> emt.parse_words("the 11st Thursday of Q4 2026")
Traceback (most recent call last):
    ...
earthmetrictime.ParseError: wrong ordinal suffix: 'the 11st Thursday of Q4 2026'
```

Recurrences fall on the same day numbers every year: "every third Monday of the quarter" is days
14, 105, 196 and 287.

```pycon
>>> [emt.nth_weekday_of_quarter(2026, q, 3, 1) for q in (1, 2, 3, 4)]   # (week_year, quarter, n, iso_weekday)
[14, 105, 196, 287]
>>> emt.nth_weekday_of_quarter(2026, 4, -1, 5)         # the last Friday of Q4
361
>>> emt.nth_weekday_of_year(2026, 50, 4)               # the 50th Thursday: n is the ISO week
346
>>> t.next_quarterly(3, 1).words()                     # the next one after t
'the 3rd Monday of Q1 2027'
```

## The instant

`EMT` is an immutable, hashable, ordered value holding integer nanoseconds since the Unix epoch.

```pycon
>>> t = emt.EMT.parse("2026@346.53412")
>>> t.unix_ns
1796906947968000000
>>> t.fields
Fields(week_year=2026, day=346, ns_of_day=46147968000000, weekday=3, week=49, quarter=3, leap_week=False, long_year=True, mjd_day=61384)
>>> t.stamp(), t.stamp(3), t.date()           # fractions are truncated, never rounded
('2026@346.53412', '2026@346.534', '2026@346')
>>> t.time(), t.time(5), t.clock(), t.short() # clock and short forms are for display only
('534emt', '534.12emt', '.534', '@346.534')
>>> t.mjd(3), t.restricted(3), t.url(3)       # day count; where "@" is forbidden; inside URLs
('mjd61384.534', '2026emt346.534', '2026%40346.534')
>>> t.spoken()                                # how it is said in English
'five thirty-four E M T'
>>> f"{t:.3} is {t:time} on {t:date}"         # format spec: [form][.digits]
'2026@346.534 is 534emt on 2026@346'
```

Parsing is strict (whole string, ASCII digits, real days only) and returns the **earliest
instant** of the interval the text names:

```pycon
>>> emt.EMT.parse("2026@346.534") == emt.EMT.parse("2026emt346.534") == emt.EMT.parse("mjd61384.534")
True
>>> emt.EMT.parse_url("2026%40346.534").stamp(3)
'2026@346.534'
>>> emt.parse_time("534.12emt")               # a time alone is not an instant: ns of day
46147968000000
>>> emt.EMT.parse("2025@364")                 # 2025 is a short year
Traceback (most recent call last):
    ...
earthmetrictime.ParseError: day 364 out of range for week-year 2025: '2025@364'
```

Arithmetic: days and weeks are plain addition; "a year later" keeps the day number.

```pycon
>>> from earthmetrictime import EMT, Duration, DAY, WEEK, MILLIDAY
>>> (t + WEEK).date(), (t + 3 * MILLIDAY).time(), t.plus_days(30).date()
('2026@353', '537emt', '2027@005')
>>> EMT.parse("2026@370").plus_years(1).date()   # leap-week day into a short year clamps to 363
'2027@363'
>>> EMT.parse("2026@370").plus_years(1, overflow="raise")
Traceback (most recent call last):
    ...
ValueError: day 370 does not exist in week-year 2027
>>> (EMT.parse("2026@346.6") - EMT.parse("2026@346.5375")).format("md", 1)
'62.5md'
>>> str(Duration.of(millidays=62, microdays=500)), Duration.of(days=7) == WEEK
('0.062d', True)
>>> Duration.parse("62.5md") == Duration.parse("0.0625d"), Duration.parse("10ud").ns
(True, 864000000)
>>> t.lossless(), EMT.parse(EMT(1796906947968000001).lossless()).unix_ns   # exact text
('2026@346.53412', 1796906947968000001)
```

### Units of duration

Five constants, each an exact `Duration` (integer nanoseconds; `emt.UNITS` lists them with their
symbols): `DAY` (d), `DECIDAY` (dd, 2 h 24 min), `CENTIDAY` (cd, 14 min 24 s), `MILLIDAY`
(md, 86.4 s) and `MICRODAY` (ud, 0.0864 s). A clock reading `.534` is 5 deci, 3 centi, 4 milli.
Every symbol parses, and any of them can be asked for when formatting; the default output stays
in days.

```pycon
>>> from earthmetrictime import CENTIDAY, DECIDAY
>>> Duration.parse("2cd") == 2 * CENTIDAY, Duration.parse("1dd") == DECIDAY
(True, True)
>>> half_hour = Duration.from_timedelta(dt.timedelta(minutes=30))
>>> half_hour.format("cd", 2), str(half_hour)
('2.08cd', '0.020d')
>>> half_hour.words(), half_hour.words(style="formal")   # everyday and formal names
('2 centi', '2 centidays')
>>> Duration.parse_words("1 deci") == DECIDAY, Duration.parse_words("0.5 days").format("dd", 0)
(True, '5dd')
```

In words, `unit="auto"` picks the largest unit holding one whole; the everyday names (deci, centi,
milli, micro) have no plural, and the singular is used only for exactly 1 or -1.

There are no floats anywhere: `EMT(1.5)`, `Duration.of(days=0.5)` and `EMT.from_unix_seconds(time.time())`
raise `TypeError`. Use `time.time_ns()` (that is what `emt.now()` does).

## Adapters

Every adapter converts through the instant. Optional libraries are imported only by their own
submodule; `import earthmetrictime` imports nothing outside the standard library.

| You have | To EMT | From EMT | Notes |
|---|---|---|---|
| `datetime.datetime` | `EMT.from_datetime(dt)` | `t.to_datetime()` | aware = exact; **naive = UTC**; result is aware UTC, floored to µs |
| `datetime.date` | `EMT.from_date(d)` | `t.to_date()` | 00:00 UTC of that Gregorian date |
| `datetime.timedelta` | `Duration.from_timedelta(td)` | `d.to_timedelta()` | also `t + timedelta(...)` |
| `time.time_ns()` | `EMT(ns)`, `emt.now()` | `t.unix_ns` | also `from_unix_seconds/ms/us`, `to_unix_seconds/ms` |
| ISO 8601 text | `EMT.from_iso(s)` | `t.to_iso(digits)` | nanosecond-exact, any year, no `datetime` range limit |
| `numpy.datetime64` | `emt.numpy.from_datetime64(x)` | `emt.numpy.to_datetime64(t, unit)` | any unit |
| NumPy arrays | `emt.numpy.format_stamp(a)`, `.fields(a)`, `.week_year(a)` … | `emt.numpy.parse(strings)`, `.from_fields(...)` | vectorised int64 |
| `pandas.Timestamp` | `emt.pandas.from_timestamp(ts)` | `emt.pandas.to_timestamp(t)` | keeps nanoseconds |
| `Series` / `DatetimeIndex` | `s.emt.stamp()`, `s.emt.week_year`, `s.emt.fields()`, `s.emt.iso_week`, `s.emt.words()` … | `s.emt.parse()`, `emt.pandas.from_fields(...)` | the `.emt` accessor |
| `arrow.Arrow` | `emt.arrow.from_arrow(a)` | `emt.arrow.to_arrow(t)` | |
| `pendulum.DateTime` | `emt.pendulum.from_pendulum(p)` | `emt.pendulum.to_pendulum(t)` | |
| free-form text | `emt.dateutil.parse("10 Dec 2026 12:48 UTC")` | | via `dateutil.parser`; no zone = UTC |
| "whatever this is" | `EMT.from_any(x)` | | EMT/ISO text, datetime, date, datetime64, Timestamp, Arrow, Pendulum |
| `logging` | `emt.logging.EMTFilter()` | | adds `%(emt)s` and `%(utc)s` to records |

(`emt.numpy` here means `import earthmetrictime.numpy`; each adapter submodule must be imported explicitly.)

### pandas

```pycon
>>> import pandas as pd
>>> import earthmetrictime.pandas                      # registers the .emt accessor
>>> df = pd.DataFrame({"seen": pd.to_datetime(["2026-12-10 12:48:57.6", "2027-01-01 00:00:00.0"], utc=True)})
>>> df["emt"] = df["seen"].emt.stamp(3)
>>> df["week_year"] = df["seen"].emt.week_year         # there is no .emt.year
>>> df[["emt", "week_year"]].values.tolist()
[['2026@346.534', 2026], ['2026@368.000', 2026]]
>>> list(df["seen"].emt.fields().columns)
['week_year', 'day', 'ns_of_day', 'weekday', 'week', 'quarter', 'leap_week', 'long_year', 'mjd_day']
>>> df["emt"].emt.parse().equals(df["seen"].astype("datetime64[ns, UTC]"))   # strings back to UTC datetimes
True
```

Time-zone-aware columns convert through the instant and naive columns are taken as UTC. `NaT`
becomes `<NA>` (nullable `Int64` / `boolean`, never float) or `None` in string results. Both
directions are vectorised int64 arithmetic: on the machine this was built on, a million stamps
format in about 0.3 s and parse back in about 0.3 s, against roughly 4 s for a Python loop
(figures in `STATUS.md`). Parsing takes the bulk path when the column holds same-length stamps,
which is what `.emt.stamp()` writes, and the strict scalar parser otherwise; results are identical.

### NumPy

```pycon
>>> import numpy as np
>>> import earthmetrictime.numpy as emt_np
>>> a = np.array(["2026-12-10T12:48:57.6", "2027-01-01"], dtype="datetime64[ms]")
>>> emt_np.format_stamp(a, 3).tolist(), emt_np.week_year(a).tolist()
(['2026@346.534', '2026@368.000'], [2026, 2026])
>>> emt_np.from_datetime64(np.datetime64("2026-12-10T12:48:57.6")).stamp(3)
'2026@346.534'
```

### Logs

Keep machine logs on ISO 8601 UTC and carry the stamp as an *extra* field: log scrubbers that
redact e-mail addresses will otherwise delete it.

```python
import logging, earthmetrictime.logging as emt_logging
handler = logging.StreamHandler()
handler.setFormatter(emt_logging.EMTFormatter())          # or EMTJsonFormatter()
# 2026-12-10T12:48:57.600Z emt=2026@346.53400 INFO app started
# {"time": "2026-12-10T12:48:57.600000Z", "emt": "2026@346.53400", "level": "INFO", ...}
```

`EMTFilter` adds `%(emt)s` and `%(utc)s` to records for a formatter you already have.

## Frameworks

Optional extras, each in its own submodule; nothing here is imported unless you import it.

| Framework | Extra | What you get |
|---|---|---|
| pydantic v2 | `[pydantic]` | `earthmetrictime.pydantic.EMTStamp`, `EMTDuration`: field types, lossless JSON, JSON Schema |
| Django | `[django]` | `earthmetrictime.django.fields.EMTField` (UTC date-time column), `EMTStampField` (lossless text column), `forms.EMTFormField`, template filters via `{% load emt %}` |
| Django REST framework | `[drf]` | `earthmetrictime.django.rest.EMTSerializerField` (also picked up by `ModelSerializer`) |
| SQLAlchemy 2 | `[sqlalchemy]` | `earthmetrictime.sqlalchemy.EMTDateTime` (timestamptz), `EMTNanoseconds` (BIGINT, lossless) |
| Jinja2 / Flask | `[jinja2]` | `earthmetrictime.jinja2.install(env)`: `emt`, `emt_time`, `emt_date`, `emt_short`, `emt_spoken`, `emt_words`, `emt_duration_words`, `emt_html` |
| `logging` | none | `earthmetrictime.logging.EMTFormatter`, `EMTJsonFormatter`, `EMTFilter` |

```pycon
>>> from pydantic import BaseModel
>>> from earthmetrictime.pydantic import EMTStamp
>>> class Event(BaseModel):
...     at: EMTStamp
>>> Event(at="2026@346.534").at.week_year, Event(at="2026@346.534").model_dump_json()
(2026, '{"at":"2026@346.534"}')
>>> Event.model_json_schema()["properties"]["at"]["format"]
'emt-stamp'

>>> from jinja2 import Environment
>>> import earthmetrictime.jinja2
>>> env = earthmetrictime.jinja2.install(Environment(autoescape=True))
>>> env.from_string("{{ t|emt(3) }} is {{ t|emt_spoken }}").render(t=t)
'2026@346.534 is five thirty-four E M T'
>>> env.from_string("{{ t|emt_words }} ({{ t|emt_words('display') }})").render(t=t)
'the 11th Thursday of Q4 2026 (Thursday · week 50 · Q4)'
```

Django (add `"earthmetrictime.django"` to `INSTALLED_APPS` for the template filters):

```python
from earthmetrictime import EMT
from earthmetrictime.django.fields import EMTField

class Event(models.Model):
    seen = EMTField()                       # an ordinary timestamptz column; the attribute is an EMT

Event.objects.filter(seen__gte=EMT.parse("2026@346"))
# template:  {% load emt %}  {{ event.seen|emt:3 }}  {{ event.seen|emt_time }}  {{ event.seen|emt_html }}
#            {{ event.seen|emt_words }}  {{ event.seen|emt_words:"moon" }}  {{ event.took|emt_duration_words }}
```

The database columns hold ordinary values (a UTC timestamp, an integer, or a fixed-width stamp),
so other tools can read them; a naive `datetime` is always taken as UTC, whatever `TIME_ZONE` is.
Django before 5.2 accepts a stamp in `EmailField` and `urlize` links it as `mailto:`; add
`earthmetrictime.django.validators.validate_not_stamp` to such fields and render stamps with
`|emt_html`. `EMTField` and `EMTDateTime` keep microseconds; use `EMTStampField` or `EMTNanoseconds` when you
need the nanosecond back.

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host`. Strict validators (`email-validator`, pydantic,
`validators`, Django from 5.2) reject it, but Django before 5.2, the usual sign-up-form regex
and `email.utils.parseaddr` accept it, so check first:

```pycon
>>> emt.is_stamp("2026@346.534"), emt.is_stamp("someone@example.org")
(True, False)
>>> t.url(3)                  # in a URL path or query; never put a stamp directly after "//"
'2026%40346.534'
>>> t.restricted(3)           # the only fallback where "@" is forbidden (tags, DNS labels)
'2026emt346.534'
```

In Markdown and HTML, show stamps in code formatting so that nothing auto-links them.

## Command line

```
$ emt-py                         # or: python -m earthmetrictime
2026@346.53412
$ emt-py now --form all -p 3
$ emt-py convert 2026@346.534 2026-12-10T12:48:57.6Z unix:1796906937
2026-12-10T12:48:57.6Z
2026@346.53400
2026@346.53399
$ emt-py explain 2026@346.534
2026@346.534
  week-year   2026  (371 days: long, has a leap week)
  day         346  (days count from 0; last day is 370)
  weekday     Thursday  (ISO weekday 4; field weekday = 3, from 0)
  week        50 · Q4, week 11 of the quarter  (fields week = 49, quarter = 3, from 0)
  in words    the 11th Thursday of Q4 2026  /  the 50th Thursday of 2026
  moon        13, day 11  (moon 13, day 11, 2026)
  ...
$ emt-py convert "the 11th Thursday of Q4 2026"
2026-12-10T00:00:00Z
```

The tool reads the clock and never sets it. It is called `emt-py` so that it does not clash with
the project's operating-system tool `emt`.

## Functional API

Everything is also available as plain functions on integer nanoseconds, mirroring the reference
implementation: `from_unix_ns`, `to_unix_ns`, `year_start`, `year_length`, `is_long_year`,
`plus_years`, `format_stamp`, `format_date`, `format_restricted`, `format_url`, `format_short`,
`format_time`, `format_clock`, `format_mjd`, `format_duration`, `parse`, `parse_url`,
`parse_time`, `parse_duration`, `duration_words`, `parse_duration_words`, `auto_unit`, `spoken`, `labels`, `ordinal`, `words`, `parse_words`,
`nth_weekday_of_quarter`, `nth_weekday_of_year`, `next_quarterly`, plus `format_iso` /
`parse_iso`, `parse_datetime` and `is_stamp`.

`EMT.date()` and `EMT.time()` return the EMT *text* forms (`'2026@346'`, `'534emt'`), named after
the forms in the specification; this is deliberate and will not change. For `datetime` objects use
`to_date()` and `to_datetime()`.

## Limits worth knowing

- `datetime` covers Gregorian years 1–9999 at microsecond resolution; `EMT` itself is unbounded and
  nanosecond-exact. `to_datetime()` floors to the microsecond and raises `OverflowError` out of range.
- Nanosecond `datetime64` / `Timestamp` cover 1677–2262.
- A stamp names an interval, and parsing gives the earliest instant inside it. Fewer than 14
  digits is a *reading*, not a lossless encoding; 14 or more digits carry a nanosecond exactly
  (`EMT.parse(t.stamp(14)) == t`). When text must not lose precision use `t.lossless()` (the
  shortest exact stamp), or store `unix_ns` and carry the stamp beside it.
- `datetime` has microseconds, so text goes to it best through `emt.parse_datetime(text)`,
  which applies the same rule at microsecond resolution (11+ digits are exact).
- Leap seconds are not representable (`23:59:60` is rejected), as in POSIX time.

## Tests

From a checkout of the repository (the suite reads `vectors/vectors.json` and
`reference/emt_ref.py` from it, so the tests are not shipped in the package):

```
cd libs/python && pip install -e ".[all,test]" && pytest
```

The suite loads the repository's `vectors/vectors.json` in full. See `STATUS.md` for exactly what
has been run.

## Licence

MIT OR Apache-2.0, at your option (`LICENSE-MIT`, `LICENSE-APACHE`; both are included in the
package). Source and issues: <https://github.com/wrodenbusch/metric-time>.
