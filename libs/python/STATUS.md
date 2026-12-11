# Status: libs/python (`earthmetrictime` 0.1.0)

The Python library implements specification draft 7 in full: decidays and centidays, the five
unit constants, durations in words, moons, and everything from draft 6 (1-based week and quarter
labels, dates in words and their strict reading, recurrences). It passes every section of
`vectors/vectors.json`: 167 tests passed, none skipped, on Python 3.9 with the oldest supported
versions of every integration, on 3.12, and on 3.14 with the newest. The sdist and wheel build
cleanly and pass `twine check --strict`; nothing has been uploaded to PyPI.

Everything below was run on the build machine (Linux x86-64) on 2026-12-11 against specification
draft 7 (`SPEC_VERSION = "1.0-draft7"`).

## What was run, and what passed

| Environment | Result |
|---|---|
| Python 3.12.3, fresh venv, the built wheel installed as `earthmetrictime[all,test]` (current releases of every integration) | **167 passed, 0 skipped** |
| Python 3.9.25 (`python:3.9-slim`), the built wheel, oldest claimed versions of everything: numpy 1.21.6, pandas 1.5.3, arrow 1.0.3, dateutil 2.8.2, pendulum 3.2.0, Django 4.2.30, DRF 3.14.0, pydantic 2.4.2, SQLAlchemy 2.0.59, Jinja2 3.0.3 | **167 passed, 0 skipped** |
| Python 3.12.16 (`python:3.12-slim`), the built wheel, frameworks only, Django 5.1.15 (the last line that accepts stamps as e-mail) | **135 passed**, 10 skipped (numpy, pandas, arrow, pendulum, dateutil not installed) |
| Python 3.14.11 (`python:3.14-slim`), the built wheel as `earthmetrictime[all,test]` | **167 passed, 0 skipped** |
| Python 3.9 and 3.14, the built wheel, core only, no optional dependency installed | **107 passed**, 29 skipped on each (the integration tests) |
| `mypy --strict` over `src/earthmetrictime` (22 files), Python 3.12 | no issues. pandas, arrow, pendulum, dateutil, Django and DRF are treated as untyped; for `earthmetrictime.django.*` the rules against subclassing and decorating with untyped objects are switched off |

Every run installs the wheel built from a clean copy of this directory (so the `py.typed` marker
and the `emt-py` entry point are exercised) and runs the repository's test suite against the
installed copy. `pip install ".[all,test]"` installs everything the suite needs: nothing skips.

## Packaging (dry run only; nothing uploaded)

- `python -m build` from a clean copy (no `build/`, `dist/` or `*.egg-info` present): sdist and
  wheel built with no warnings; `twine check --strict` PASSED on both.
- Metadata: `License-Expression: MIT OR Apache-2.0` (PEP 639); `LICENSE-MIT` and
  `LICENSE-APACHE` are inside the wheel (`.dist-info/licenses/`) and the sdist. Project URLs:
  homepage https://earthmetrictime.org, source, issues and documentation on
  https://github.com/wrodenbusch/metric-time. All classifiers checked against `trove-classifiers`.
- The sdist contains the library only; the tests are pruned (`MANIFEST.in`) because they read the
  repository's `vectors/vectors.json` and `reference/emt_ref.py`.
- The name `earthmetrictime` was free on PyPI when the release review checked it (2026-12-10).

## Vectors (`vectors/vectors.json`, read in full from the repository, never copied)

- `instants`: all 6 576 rows, all 9 fields and all 14 written forms, through the functions and
  through the `EMT` class; plus the round-trip law on the 9 parseable forms of each row.
- Draft 7 (SPEC sections 3a and 3b): `units` 5 (the constants, by name, symbol and value),
  `duration_units` 52 rows × 6 forms (formatted in `dd` and `cd` and parsed back), `duration_words`
  50 rows × 14 forms (both styles, `auto` and fixed units, through the functions and `Duration`,
  each read back), `duration_words_ok` 19, `duration_words_bad` 24 (all rejected), `moons` 377
  (labels, words and reading back), `moons_bad` 14 (all rejected).
- Draft 6 (SPEC section 3a): `words` 377 rows (all six labels and all six written styles, through
  the functions and the `EMT` class, and every style but `display` read back), `words_bad` 17
  (all rejected), `recur_quarter` 60, `recur_year` 25, `next_quarterly` 60.
- `parse_ok` 29, `parse_bad` 41 (all rejected), `parse_url_ok` 3, `time_ok` 9, `time_bad` 17
  (all rejected), `years` 863, `plus_years` 9 (clamp and raise), `durations` 9,
  `roundtrip` 407 (12, 14 and 18 digits, stamp and MJD, `time18`), `duration_ok` 27,
  `duration_bad` 26 (all rejected), `duration_roundtrip` 200, `spoken` 1 000.
- Adapters with a narrower range test the rows they can hold and assert the count:
  - `datetime`, arrow, pendulum (microseconds, years 1–9999): 6 208 rows, compared after
    flooring to the microsecond; 368 rows are out of range.
  - `numpy.datetime64[ns]` and pandas (1677–2262): 5 297 rows, exact. `datetime64[us]`, `[ms]`
    and `[s]`: all 6 576 rows at that resolution.
  - dateutil: every 7th in-range row from year 1000 on (its parser is slow and misreads
    three-digit years); more than 700 rows.

## Framework integrations (each run with the framework installed, in the environments above)

- **pydantic v2** (`EMTStamp`, `EMTDuration`): validation from text / EMT / datetime, rejection
  of e-mail addresses and ISO text, JSON Schema (`format: emt-stamp`, a pattern checked against
  `parse_ok` and `parse_bad`), and an exact JSON round trip of all 6 576 vector instants and
  all 200 `duration_roundtrip` rows.
- **Django** (`EMTField`, `EMTStampField`, `EMTFormField`, `{% load emt %}` filters) on in-memory
  SQLite with `USE_TZ=True` and `TIME_ZONE="America/St_Johns"`: 6 208 vector rows stored and read
  back through both column types, lookups and ordering with EMT values, `auto_now_add`,
  `ModelForm`, fixtures (serialize / deserialize), `deconstruct()`.
  **PostgreSQL and MySQL were not run**; nor were real migrations (`makemigrations`).
- **Django REST framework** (`EMTSerializerField`, and its automatic use by `ModelSerializer`).
- **SQLAlchemy 2** (`EMTDateTime`, `EMTNanoseconds`) on in-memory SQLite: 5 297 vector rows
  through both types, comparisons and ordering in queries, literal rendering.
  **PostgreSQL and other dialects were not run.** SQLAlchemy 1.4 is not supported.
- **Jinja2** filters (including `emt_words` and `emt_duration_words`), with autoescape on. Flask itself was not run.
- **pandas** `.emt` accessor: `iso_week`, `iso_weekday`, `quarter_number`, `week_of_quarter`, `moon`, `day_of_moon`
  (nullable `Int64`, `<NA>` in the leap week), `weekday_name` and `words(style)` compared with the
  scalar core on all 5 297 representable vector instants.
- **`logging`**: `EMTFormatter` and `EMTJsonFormatter` keep ISO 8601 UTC as the primary timestamp
  and add the stamp as its own field; a test shows a typical e-mail scrubber deleting the stamp
  and leaving the ISO timestamp.

"Not an e-mail" per framework, measured and pinned in the tests:

| Validator | Stamp accepted as e-mail? |
|---|---|
| pydantic `EmailStr`, `email-validator`, `validators` | no |
| Django `EmailValidator`, `forms.EmailField`, DRF `EmailField`: 5.2.20, 6.0.11, 6.1.4 | no |
| the same on Django 4.2.30, 5.0.14, 5.1.15 | **yes** for `2026@346.534` and `2026@046.534` (not `2026@100.5`) |
| Django `urlize`: 4.2, 5.0, 5.1 | **yes**, linked as `mailto:`; from 5.2 left alone |
| Django `URLValidator`, DRF `URLField` (all versions) | no |
| `email.utils.parseaddr`, the usual sign-up regex | **yes** |

`earthmetrictime.django.validators.validate_not_stamp` (and `StampSafeEmailValidator`) reject a
stamp on every version; `is_stamp()` is the framework-free guard.

## Beyond the vectors

- Seeded property tests against the reference implementation (`reference/emt_ref.py`, imported
  by the tests): 20 000 random instants for fields and every formatter at every precision; 4 000
  instants × 19 precisions for the parse laws; about 60 000 randomly mutated strings on which
  this parser and the reference must accept or reject together.
- The vectorised numpy formatter is compared with the scalar core at all 19 precisions; the bulk
  parser is compared with the scalar parser on valid columns and on 1 500 corrupted ones.
- Draft 7 against the reference: `duration_words` on 5 000 random durations, units and styles;
  `parse_duration_words` on 20 000 mutated valid forms, accepting and rejecting together with the
  reference; labels including moons and the `moon` style on 2 000 random days.
- Draft 6 against the reference: labels and all six styles on 3 000 random days in years
  −3000…12000; the three recurrence functions on 3 000 random cases; `parse_words` on 20 000
  randomly mutated valid forms, accepting and rejecting together with the reference.
- Every doctest in the package and every `pycon` block in `README.md` is executed.
- SPEC §4 ("not an e-mail"): `email-validator`, `validators`, Django's `EmailValidator` /
  `URLValidator` and pydantic's `EmailStr` / `AnyUrl` **reject** `2026@346.534`, `2026@046.534`
  and `2026@100.5` (asserted). `email.utils.parseaddr` and the usual sign-up regex **accept**
  them (also asserted, as the documented hazard); `is_stamp()` is the guard.

## Before uploading (owner steps)

Everything up to the upload is done. What remains needs the owner:

1. **TODO(owner): PyPI account and credentials.** Create the `earthmetrictime` project on PyPI,
   preferably with Trusted Publishing from the GitHub repository (no stored token); otherwise an
   API token scoped to this project.
2. **TODO(owner): maintainer contact (optional).** `pyproject.toml` lists only
   "Earth Metric Time contributors". If PyPI should show a contact, add
   `maintainers = [{ name = "...", email = "..." }]` (marked in `pyproject.toml`).
3. Build from a fresh clone, never from a working tree (setuptools reuses a stale `build/lib`):
   ```
   git clone https://github.com/wrodenbusch/metric-time && cd metric-time/libs/python
   python -m pip install build twine && python -m build
   unzip -l dist/*.whl            # expect earthmetrictime/*, the two licence files, nothing else
   twine check --strict dist/*
   twine upload dist/*            # the only step that publishes
   ```

## Performance (one run on this machine, a shared box; indicative only)

One million timestamps in a pandas Series, over three runs: `week_year` 0.07 s, all nine fields
0.14–0.45 s, `.emt.stamp()` 0.26–0.31 s, `.emt.parse()` 0.31–0.32 s. A Python loop over the
scalar formatter takes about 4.2 s, and `Series.dt.strftime` about 5.6 s.

## Never executed / not done

- Windows and macOS: not run (pure Python, no platform-specific code).
- PyPy and free-threaded CPython: not run.
- Python 3.10, 3.11, 3.13: not run (3.9, 3.12 and 3.14 were).
- pandas 2.x was not run (1.5.3 and 3.1.2 were); pendulum 2.x is not supported (extra pins `>=3.0`).
- pyright was not run (mypy was).
- Nothing has been uploaded to PyPI (or TestPyPI).
- The CLI never sets the clock; there is no clock-setting code in this package.

## Notes

- Licence: MIT OR Apache-2.0 (`LICENSE-MIT`, `LICENSE-APACHE`), shipped inside the sdist and wheel.
- `EMT.date()` and `EMT.time()` return text (`'2026@346'`, `'534emt'`), named after the SPEC's
  forms; this was decided before 0.1 and is stated in the README. `to_date()` / `to_datetime()`
  give `datetime` objects.
- `earthmetrictime.logging` reads `LogRecord.created`, a float of seconds (the standard library
  offers nothing else before 3.13). It is converted to the nearest microsecond and never enters
  EMT arithmetic.
- Stricter than the reference in one respect: formatters raise for a precision outside 0–18
  (the reference does not check).
