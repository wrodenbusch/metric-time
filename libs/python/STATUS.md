# Status: libs/python (`earthmetrictime` 0.1.0)

Everything below was run on the build machine (Linux x86-64) on 2026-12-10 against specification
draft 5. Nothing here is published; nothing was uploaded to PyPI.

## What was run, and what passed

| Environment | Result |
|---|---|
| Python 3.12.3 (local venv), numpy 2.5.5, pandas 3.1.2, arrow 1.4.0, pendulum 3.3.0, dateutil, plus email-validator, validators, Django, pydantic | **99 passed, 0 skipped** |
| Python 3.9.25 (`python:3.9-slim`), core only, no optional dependency installed | **56 passed**, 22 skipped (the adapter tests) |
| Python 3.9.25, oldest claimed extras: numpy 1.21.6, pandas 1.5.3, arrow 1.0.3, dateutil 2.8.2, pendulum 3.2.0 | **93 passed**, 6 skipped (Django and pydantic not installed there) |
| Python 3.14.11 (`python:3.14-slim`), core only | **56 passed**, 22 skipped |
| Python 3.14.11, current extras (numpy 2.5.5, pandas 3.1.2) | **93 passed**, 6 skipped |
| `mypy --strict` over `src/earthmetrictime` (11 files), Python 3.12 | no issues. pandas, arrow, pendulum and dateutil are treated as untyped (`ignore_missing_imports`); the adapters' array types are `Any` |

The Docker runs install the package with `pip install .` (so the wheel build, the `py.typed`
marker and the `emt-py` entry point are exercised) and run the suite against the installed copy.

## Vectors (`vectors/vectors.json`, read in full from the repository, never copied)

- `instants`: all 6 576 rows, all 9 fields and all 14 written forms, through the functions and
  through the `EMT` class; plus the round-trip law on the 9 parseable forms of each row.
- `parse_ok` 29, `parse_bad` 41 (all rejected), `parse_url_ok` 3, `time_ok` 9, `time_bad` 17
  (all rejected), `years` 863, `plus_years` 9 (clamp and raise), `durations` 9,
  `roundtrip` 407 (12, 14 and 18 digits, stamp and MJD, `time18`), `duration_ok` 17,
  `duration_bad` 20 (all rejected), `duration_roundtrip` 200, `spoken` 1 000.
- Adapters with a narrower range test the rows they can hold and assert the count:
  - `datetime`, arrow, pendulum (microseconds, years 1–9999): 6 208 rows, compared after
    flooring to the microsecond; 368 rows are out of range.
  - `numpy.datetime64[ns]` and pandas (1677–2262): 5 297 rows, exact. `datetime64[us]`, `[ms]`
    and `[s]`: all 6 576 rows at that resolution.
  - dateutil: every 7th in-range row from year 1000 on (its parser is slow and misreads
    three-digit years); more than 700 rows.

## Beyond the vectors

- Seeded property tests against the reference implementation (`reference/emt_ref.py`, imported
  by the tests): 20 000 random instants for fields and every formatter at every precision; 4 000
  instants × 19 precisions for the parse laws; about 60 000 randomly mutated strings on which
  this parser and the reference must accept or reject together.
- The vectorised numpy formatter is compared with the scalar core at all 19 precisions; the bulk
  parser is compared with the scalar parser on valid columns and on 1 500 corrupted ones.
- Every doctest in the package and every `pycon` block in `README.md` is executed.
- SPEC §4 ("not an e-mail"): `email-validator`, `validators`, Django's `EmailValidator` /
  `URLValidator` and pydantic's `EmailStr` / `AnyUrl` **reject** `2026@346.534`, `2026@046.534`
  and `2026@100.5` (asserted). `email.utils.parseaddr` and the usual sign-up regex **accept**
  them (also asserted, as the documented hazard); `is_stamp()` is the guard.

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
- The package has not been built into an sdist or uploaded anywhere.
- The CLI never sets the clock; there is no clock-setting code in this package.

## Notes

- Licence: the owner has not chosen one. `pyproject.toml` says `LicenseRef-Proprietary` with the
  "Other/Proprietary License" classifier; there is no LICENSE file.
- `earthmetrictime.logging` reads `LogRecord.created`, a float of seconds (the standard library
  offers nothing else before 3.13). It is converted to the nearest microsecond and never enters
  EMT arithmetic.
- Stricter than the reference in one respect: formatters raise for a precision outside 0–18
  (the reference does not check).
