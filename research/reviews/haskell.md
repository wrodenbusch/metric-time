# Pre-release review: `libs/haskell` (Hackage package `earthmetrictime` 0.1.0.0)

**Verdict: READY AFTER FIXES.** The arithmetic is correct and well tested. The package as uploaded would
ship without its licence text, its test suite fails when built from the sdist, and two documents still
say "no licence / not on Hackage".

Reviewed 2026-12-10 against SPEC.md draft 5, `reference/emt_ref.py`, `vectors/vectors.json`, at commit
`da6d34c`. Everything was run in a temporary copy (`/tmp/hsrev`) with the official `haskell:9-slim` image (GHC
9.14.1, cabal-install 3.16.1). Nothing in the repository was changed.

## What was run

| Check | Result |
|---|---|
| `cabal build all` / `cabal test` (in the repository layout) | pass: 297,268 checks, 0 failures. The suite asserts the exact row count of every vectors section, and those counts match `vectors.json` (6576 instants, 29/41/3/9/17/863/9/9/407/17/20/200/1000). Every section SPEC §5.3 requires is loaded and checked, `spoken` included. |
| `cabal check` | "No errors or warnings". It does **not** flag the missing `license-file(s)` (see B1). |
| `cabal sdist` | tarball contains only README, cabal file, `src/`, `app/`, `test/`: **no LICENSE files** |
| `cabal test` from the unpacked sdist | **FAIL** (exit 1): opens `../../vectors/vectors.json`, which does not exist there |
| `cabal haddock` | 100 % documented; one ambiguous-identifier warning (type vs. constructor `UTCTime`) |
| Hand probes (long inputs, edge strings) | see S1; edge strings all agree with the reference |
| Hackage name lookup (read-only HTTP GET) | `earthmetrictime`, `earth-metric-time`, `emt` all return 404: the name is free |

## Correctness against SPEC and the reference

Nothing wrong found.

- Floor division: `div`/`mod` everywhere a value can be negative (`src/EarthMetricTime.hs:122-149, 260-284, 329, 357, 367, 447`).
  `quot`/`rem` appear only on non-negative values (`abs units` at 358, 579-580, and `spoken` on 0-999 at
  421-427). Correct.
- Truncation: fractions are `floor(ns*10^p / day)`; MJD floors toward minus infinity (`mjd-0.750` parses
  and `mjd 0` gives `mjd-1`, matching the reference); durations truncate the magnitude toward zero.
- Earliest-instant parse rule: `earliest` (441-447) is a line-for-line port of `_earliest`; duration parse applies it to the
  magnitude, as the spec says. The roundtrip and duration_roundtrip vectors plus 50,000 generated cases
  confirm `format(parse(s)) == s` and exactness from 14 digits.
- Strictness: probes matched the reference on `MJD-1` (accepted, as the reference's `MJD ?` allows),
  `MJD  1`, `mjd-0`, `mjd-0.000`, `-0000@000`, `02026@000`, `+2026@346`, `2026@346.`, 19 fraction digits,
  `534.emt`, `534EMT`, 16-digit time decimals, `00d`, `1.d`, `+1d`, Greek mu `μd` (rejected) versus micro sign `µd` (accepted). `isDigit` is ASCII-only.
- Range: week-years ±999,999,999, a documented deliberate limit. Out-of-range input returns `Left OutOfRange`.
  The SPEC's −5000…20000 vectors are covered with 0 skipped.
- Naming: there is no `year` accessor. The field is `weekYear`, and the docs explain why (1 January 2027 is `2026@368`). There is no floating point.
- Durations: SPEC grammar, `ud` written and `µd` accepted, all vectors pass.

## Blockers

**B1. The licence text is not in the package.** `earthmetrictime.cabal:11` declares `license: (MIT OR Apache-2.0)`, but there
is no `license-files:` field, so `cabal sdist` leaves out `LICENSE-MIT` and `LICENSE-APACHE` and Hackage
shows no licence file. MIT requires its notice to travel with the code. The SPDX expression itself is valid for
`cabal-version: 2.4` (SPDX expressions are allowed from 2.2). `cabal check` 3.16 does not catch this, so do not rely on it.
Fix, after line 11:
```
license-files:      LICENSE-MIT
                    LICENSE-APACHE
```
Then re-run `cabal sdist` and confirm with `tar tzf` that both files are inside.

**B2. The test suite fails when built from the sdist.** `test/Main.hs:31` defaults to `../../vectors/vectors.json`, and
`vectors.json` is not in the tarball. Hackage builders and Stackage/nixpkgs, which run tests from the sdist, will see a failing
package. Fix (pick one): (a) add a copy at `libs/haskell/test/vectors.json` plus `extra-source-files: test/vectors.json`
and default to that path, with a repo CI step that `cmp`s it against `../../vectors/vectors.json` so it cannot drift; or (b) if no vectors file is found and no argument is given,
print "vectors.json not found; skipped" and run only the self-contained checks, exiting 0. Option (a) is better, because the
vectors are the conformance claim. (STATUS.md says "no converted copy is committed", but a verbatim copy is not a converted one.)

**B3. STATUS.md says the package must not be uploaded.** `STATUS.md:33-36` still reads "The owner has not chosen a licence:
the `.cabal` file says `license: NONE` and there is no LICENSE file, so the package must not be uploaded to Hackage."
That is false since `da6d34c`. Replace it with "Dual-licensed MIT OR Apache-2.0 (`LICENSE-MIT`, `LICENSE-APACHE`)."
STATUS.md is not in the sdist, so this does not change the upload itself. It is a blocker because it is the project's own record saying "do not release".

## Should fix

**S1. Parsing can be made to burn CPU with a long string (quadratic).** `digitsToInteger` (`src/EarthMetricTime.hs:450`) folds
digit by digit into an `Integer`, which is O(n²). Measured: `parseDuration` on 300,000 digits takes 2.8 s and
`parseInstant ("mjd-" ++ 300000 digits)` takes 2.8 s. A 1 MB request would cost roughly 30 s of CPU per call.
- `parseDuration` (591-605) has no length limit at all.
- In `parseMjd` the negative-zero test at line 494 forces `units` before the `length whole > 15` range check at line 495.
  Positive MJDs and stamps already return immediately (0.03 s).

Fix: in `parseMjd`, move line 495 above line 493/494. In `parseDuration`, reject an integer part
longer than about 40 digits with `Left OutOfRange` before converting (or document a bound). Add a test that a 10^6-digit input returns fast.

**S2. The README is written for the monorepo, not for Hackage.** `README.md:11-17` says "not on Hackage; … from a checkout" and
links `../../SPEC.md` (line 6) and `STATUS.md` (line 66). Those links are dead on Hackage, and README is shipped as `extra-doc-files`.
Fix: install becomes `build-depends: earthmetrictime >=0.1 && <0.2`, and link the spec by absolute URL
(the GitHub blob URL, or earthmetrictime.com).

**S3. No `source-repository` or `bug-reports` in the cabal file.** Hackage shows neither. Add:
```
bug-reports:        https://github.com/wrodenbusch/metric-time/issues
source-repository head
  type:     git
  location: https://github.com/wrodenbusch/metric-time
  subdir:   libs/haskell
```
(adjust if the repository is private, otherwise the links are dead).

**S4. The test suite's dependencies have no bounds.** `earthmetrictime.cabal:39` reads `build-depends: base, containers, time, earthmetrictime`. The library's own
bounds (`base >=4.14 && <5, time >=1.9 && <2`) are fine and `cabal check` accepts this, but `containers` is unbounded. Add
`containers >=0.6 && <0.9` and repeat the `base`/`time` bounds (or move them into the `common shared` stanza).
STATUS.md admits the lower bounds were never tested on anything but GHC 9.14.1. Either build once on GHC 8.10 (base 4.14, time
1.9.3) or raise the lower bounds to what has been tested, and add `tested-with: GHC == 9.14.1`.

**S5. The package installs an executable called `emt`.** `cabal install earthmetrictime` puts a binary with a very generic name on PATH, and its
main use is the cross-check batch protocol. Consider a `flag cli` (default False) guarding the executable, or renaming it
`earthmetrictime`/`emt-hs`. This is a judgement call, but it is hard to undo after release.

## Nits

- `src/EarthMetricTime.hs:199-205`: the `Show` instance produces a stamp, not Haskell syntax, and there is no `Read`. That is unidiomatic
  (`show` is meant to produce Haskell syntax), but it is documented and convenient. At minimum say in the Haddock that `show` is not `read`-able. Also `Fields` derives `Show`, so
  `show (fields t)` prints a record that is fine.
- Name clashes with the `time` package: `addDays` collides with `Data.Time.Calendar.addDays`. A user who writes `import Data.Time` plus
  `import EarthMetricTime` gets ambiguity errors. Recommend `import qualified EarthMetricTime as Emt` in the README and Haddock.
  `parseTime`/`timeOfDay` are near-misses of familiar `time` names, which is mildly confusing. The top-level module name `EarthMetricTime`
  is acceptable; `Data.Time.EarthMetric` would be more conventional but is not required.
- `src/EarthMetricTime.hs:169-170`: `isLongYear` returns `False` for out-of-range years instead of an error. This is documented, but `yearLength` returns `Either` and this does not.
- `src/EarthMetricTime.hs:636-637`: `getCurrentInstant` builds `Instant` without the range check. Harmless in practice.
- `src/EarthMetricTime.hs:435`: `spokenInstant` uses `either (const "")`. That branch is unreachable because `millidays` is always 0-999; fine, but a comment would help.
- The String-only API (no `Text`) is fine for 0.1. Consider `NFData`/`Generic` instances later.
- Haddock emits one "ambiguous identifier, defaulting to `Data.Time.Clock.Internal.UTCTime`" warning. Write `'UTCTime'` as `t'UTCTime'` (or `'Data.Time.Clock.UTCTime'`) in the doc comments.
- `app/Main.hs:72`: `-p` goes through `fromInteger :: Integer -> Int`, so `-p 18446744073709551621` wraps to 5. Bound it as `request` does.
- `version: 0.1.0.0` is fine under PVP; just make sure "0.1" in announcements means this.

## Security

There is no I/O in the library apart from reading the clock, no FFI, no unsafe functions, and no partial functions except the documented
`error` in the shorthand formatters (precision outside 0-18) and `!!` on indices guarded to 0-19 or 2-9. The only finding is S1
(CPU exhaustion on long untrusted strings). Parsers reject surrounding whitespace and non-ASCII digits, and `isStamp`
implements the SPEC §4 guard and is tested on the three required examples.
