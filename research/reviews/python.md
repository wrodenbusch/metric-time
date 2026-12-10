# Pre-release review: `libs/python` (`earthmetrictime` 0.1.0)

**Verdict: READY AFTER FIXES** (no correctness blockers; fix the packaging/metadata items below before `twine upload`).

Reviewer: independent agent, 2026-12-10. Read-only review; nothing in the repository was edited.
(Side effect to note: `python -m build` run against the source tree refreshed the already-present,
git-ignored `libs/python/build/` and `src/earthmetrictime.egg-info/`.)

## What was verified

- `_core.py` compared line by line with `reference/emt_ref.py`: `days_from_civil`/`civil_from_days`,
  `year_start`, `from_unix_ns`, `plus_years`, all formatters, `_earliest`, `parse`, `parse_url`,
  `parse_time`, `format_duration`, `parse_duration`, `spoken` are the same algorithms. Every
  division is `//`/`divmod`/`%` on Python ints (floor semantics); fractions use `* 10**p // NS_PER_DAY`
  (truncation, never rounding); MJD truncates toward minus infinity; durations truncate toward zero
  on the magnitude; regexes use `[0-9]` (ASCII only) and `\A…\Z` (no trailing-newline loophole).
  Parse returns the earliest instant in the interval (`_earliest`, identical to the reference).
  Year rules (4 digits, no leading zeros beyond 4, no `-0000`), day-exists check, 1–18 fraction
  digits, 3-digit time with up to 15 extra digits: all match.
- Naming rule: no public attribute, field, accessor or column called `year` (`Fields`, `EMT`,
  pandas `.emt`, numpy functions checked). `hasattr(EMT, "year")` is False.
- No-float rule: `EMT(1.5)`, `Duration.of(days=0.5)`, `EMT.from_unix_seconds(time.time())` all
  raise `TypeError` (checked). The only float is `LogRecord.created` in `logging.py:26`, documented.
- Built sdist + wheel in a clean venv (`python -m build`), `twine check` PASSED on both. Installed
  the wheel with all extras (numpy, pandas, arrow, pendulum, dateutil, pydantic, Django+DRF,
  SQLAlchemy, Jinja2, email-validator, validators) on Python 3.12 and ran the repo test suite
  against the installed copy: **all passed, 0 skipped** (~20 s).
- The suite really loads the full `vectors/vectors.json` (`tests/conftest.py:9-18`, asserts 6 576
  instants) and every required category is exercised with exact count assertions
  (`tests/test_vectors.py`): instants (fields + 14 forms + round-trip law), parse_ok 29,
  parse_bad 41, parse_url_ok 3, time_ok 9, time_bad 17, years 863, plus_years 9, durations 9,
  roundtrip 407, duration_ok 17, duration_bad 20, duration_roundtrip 200, spoken 1000.
  Property tests compare against the reference itself.
- README: every `pycon` block is executed by `tests/test_docs.py` (passes); the CLI examples
  (`emt-py`, `now --form all -p 3`, `convert …`, `explain …`) were run by hand and match.
  The two README tracebacks produce exactly the messages shown.
- SPEC §4: `is_stamp()`, `django.validators.validate_not_stamp` / `StampSafeEmailValidator`,
  pydantic `EMTStamp` rejecting e-mail addresses, `logging` keeping ISO 8601 as the primary
  timestamp, `url()`/`restricted()` helpers; `tests/test_not_an_email.py` asserts the three
  required strings against the real validators. Satisfies §4.1–4.5.
- PyPI name: `https://pypi.org/pypi/earthmetrictime/json` returns 404, so **the name is free**
  (also `earth-metric-time`; note `emt` is taken).
- Supply chain: zero runtime dependencies; build backend setuptools only; no install hooks, no
  `setup.py`, no network or subprocess in the package; extras are lower-bounded only.

## Findings

### Blockers

None in the code. The items below are "should-fix before upload"; the first two are the ones I
would not publish without.

### Should-fix

1. **`pyproject.toml:11,15-16` — deprecated licence metadata; future builds will fail.**
   `license = { text = "MIT OR Apache-2.0" }` plus `License ::` classifiers makes setuptools print
   "`project.license` as a TOML table is deprecated … By 2027-Feb-18, you need to update your
   project" and "License classifiers are deprecated". Because `build-system.requires` is an
   unpinned `setuptools>=61`, a build after that date (including any downstream rebuild from the
   sdist) will break. Fix (PEP 639):
   ```toml
   [build-system]
   requires = ["setuptools>=77"]
   [project]
   license = "MIT OR Apache-2.0"
   license-files = ["LICENSE-MIT", "LICENSE-APACHE"]
   ```
   and delete the two `License :: OSI Approved ::` classifiers.

2. **`STATUS.md:102-103` — stale "no licence" text.** It still says "the owner has not chosen one.
   `pyproject.toml` says `LicenseRef-Proprietary` … there is no LICENSE file." All three claims are
   now false (MIT OR Apache-2.0, two licence files present and shipped in the wheel). Replace with
   "Licence: MIT OR Apache-2.0 (LICENSE-MIT, LICENSE-APACHE)". Also update STATUS line "The package
   has not been built into an sdist" once the release build is made.

3. **sdist ships a test suite that cannot run.** The sdist includes `tests/test_*.py` but **not**
   `tests/conftest.py`, and the tests need `../../../vectors/vectors.json` and
   `../../../reference/emt_ref.py` (`tests/conftest.py:8-9`). Running `pytest` in the unpacked sdist
   gives dozens of `fixture 'vectors' not found` errors (verified). Distro/conda packagers run sdist
   tests. Fix either way: (a) exclude tests from the sdist with a `MANIFEST.in`
   (`prune tests`), or (b) ship them properly: add `include tests/conftest.py`, copy
   `vectors.json` and `emt_ref.py` into the sdist at build time, and make `conftest.py` look next
   to itself first and `pytest.skip` if absent. (a) is the 0.1 answer.

4. **`pyproject.toml:39-40` — no source/issue URL.** Only `Homepage` is set, so the PyPI page has
   no "Source" or "Issues" link, and a library with no linked source is a trust problem for a time
   library. Add `Source`, `Issues` and `Documentation` (pointing at a *public* repository; the
   tailnet Forgejo is not reachable by users, so do not use it here).

5. **`pyproject.toml:36` — the `all` extra is not all.** It omits pydantic, Django, DRF,
   SQLAlchemy and Jinja2. README:225 tells contributors `pip install -e ".[all,test]" && pytest`,
   which then silently skips every framework test that STATUS.md reports as passing. Either
   include them in `all`, or rename to `adapters` and add a `dev`/`test` extra listing everything
   the 118-test run needs (incl. `email-validator`, `validators`), and fix the README command.

6. **Release hygiene: stale build artefacts in the working tree.** `libs/python/build/lib/` and
   `src/earthmetrictime.egg-info/` (dated 08:19, before the licence change) exist. setuptools reuses
   `build/lib`, so a module deleted from `src/` would still be packed into the wheel. They are
   git-ignored, so the risk is only when publishing from this checkout. Publish from a fresh clone,
   or `rm -rf build src/*.egg-info dist` immediately before `python -m build`; inspect
   `unzip -l dist/*.whl` before upload.

7. **API decision to make before freezing 0.1: `EMT.date()` and `EMT.time()` return strings.**
   In Python, `datetime.date()`/`.time()` return `date`/`time` objects; here `t.date()` returns
   `'2026@346'` and `t.time()` returns `'534emt'`, while the object conversion is `to_date()`.
   Users with `datetime` muscle memory will be surprised, and renaming after publication is a
   breaking change. Acceptable if intentional (it mirrors the SPEC form names), but decide now;
   if kept, say so explicitly in the README table.

### Nits

- `_core.py:21` / README:93: `ParseError` displays as `earthmetrictime._core.ParseError` in
  tracebacks and docs. Set `ParseError.__module__ = "earthmetrictime"` (and likewise for
  `EMT`, `Duration`, `Fields` in `__init__.py`) so the public path is shown.
- `_core.py:319-321` vs `_core.py:235`: `parse(b"…")` raises `TypeError`, but
  `parse_duration(b"…")` raises `ParseError`. Make `parse_duration` raise `TypeError` for non-str
  like the others.
- `_instant.py:526-562`: `plus_days`, `plus_years`, `start_of_*`, `truncate`, `__add__` return
  `EMT(...)` while the classmethods return `cls(...)`; a subclass loses its type on arithmetic
  (`type(S(1).plus_days(1))` is `EMT`, checked). Use `type(self)(...)` or make the class `final`
  (`typing.final` / document "do not subclass").
- `_instant.py:107`: `Duration(0) == timedelta(0)` is `False` although `Duration + timedelta`
  works. Either compare with `timedelta` too or document it.
- `__init__.py:53` and `pyproject.toml:3`: version is duplicated. Use
  `dynamic = ["version"]` + `[tool.setuptools.dynamic] version = {attr = "earthmetrictime.__version__"}`.
- `pyproject.toml:14-21`: add `Programming Language :: Python :: 3.9` … `3.14`,
  `Operating System :: OS Independent`, `Topic :: Software Development :: Libraries`,
  `Intended Audience :: Developers`. Python 3.9 has been end-of-life since Oct 2025; supporting it
  is fine (it is tested), but consider `>=3.10` to drop the `typing_extensions` fallback path in
  `pydantic.py:32-35`, which is dead code on 3.9+ anyway (`Annotated` is in `typing` from 3.9).
- `pydantic.py:7` docstring: `took: EMTDuration = None` is a type lie; use
  `Optional[EMTDuration] = None`.
- Submodules named `numpy`, `pandas`, `logging`, `arrow`, `dateutil`, `jinja2`, `pydantic` shadow
  the real packages for anyone who runs a script from inside the package directory, and make
  `from earthmetrictime import *`-style reading confusing. Works correctly as written (absolute
  imports); just be aware it is unusual.
- Console script is `emt-py` (`pyproject.toml:43`). Presumably to avoid clashing with the project's
  OS tool `emt`; worth one line in the README saying why.
- `logging.py:26` rounds `LogRecord.created` to the nearest microsecond; documented and justified,
  but it is the one place a value can land after the true clock reading by < 0.5 µs.
- Thread-safety: instances are immutable; the lazy `_f` field cache (`_instant.py:350-356`) is a
  benign race (idempotent value). No module-level mutable state in the core. Fine.

## Summary for the owner

The core is a faithful, well-tested port of the reference: floor division, truncation, the
earliest-instant parse rule, strictness and the `week_year` rule are all right, and the suite
genuinely runs every vector category plus differential tests against the reference. What stands
between this and `twine upload` is packaging: modernise the licence fields (they stop building
in February 2027), correct the stale licence note in STATUS.md, stop shipping a broken test suite
in the sdist, add a public source URL, and build from a clean tree. The name `earthmetrictime` is
free on PyPI.
