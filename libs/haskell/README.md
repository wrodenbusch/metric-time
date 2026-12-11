# earthmetrictime — Earth Metric Time for Haskell

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This package
provides an `Instant` type over `Integer` nanoseconds, adapters for the `time` package, and formats
and strictly parses every written form of the
[specification](https://github.com/wrodenbusch/metric-time/blob/main/SPEC.md), writes and reads dates
in words ("the 11th Thursday of Q4 2026"), and computes quarterly recurrences. It depends only on
`base` and `time`, both of which ship with GHC.

## Install

The package is **not yet published on Hackage**. Once it is, this will work:

```cabal
build-depends: earthmetrictime >=0.1 && <0.2
```

Until then, use it from a checkout of <https://github.com/wrodenbusch/metric-time>: add
`packages: libs/haskell` (the path to this directory) to your `cabal.project`.

## Example

```haskell
import qualified EarthMetricTime as Emt   -- qualified: addDays and parseTime also exist in Data.Time
import Data.Time.Clock (getCurrentTime)

main :: IO ()
main = do
  let Right t = Emt.parseInstant "2026@346.534"          -- strict; Left SyntaxError / OutOfRange otherwise
  putStrLn (unwords [Emt.stamp 5 t, Emt.stamp 3 t, Emt.timeOfDay 3 t])   -- 2026@346.53400 2026@346.534 534emt
  putStrLn (Emt.instantInWords Emt.Display t)            -- Thursday · week 50 · Q4
  putStrLn (Emt.instantInWords Emt.Quarter t)            -- the 11th Thursday of Q4 2026
  print (Emt.toUTCTime t)                                -- 2026-12-10 12:48:57.6 UTC
  getCurrentTime >>= print . fmap (Emt.stamp 5) . Emt.fromUTCTime   -- or Emt.getCurrentInstant
```

## Weeks, quarters and dates in words

Day numbers count from 0, because a day number is a measurement (days elapsed). Weeks, weekdays and
quarters are labels and count from 1, as in every calendar: `labels 2026 346` gives ISO week 50,
weekday 4 (Thursday), `Just 4` for the quarter and `Just 11` for the week of the quarter. The leap week
(days 364–370 of a long year) belongs to no quarter, so those two are `Nothing` there. The `Fields`
record keeps its 0-based `week`, `weekday` and `quarter` for arithmetic.

| `WordStyle` | `dateInWords style 2026 346` |
|---|---|
| `DayNumber` | `2026 day 346` |
| `Quarter` | `the 11th Thursday of Q4 2026` (leap week: `leap Thursday 2026`) |
| `Season` | `the 11th Thursday of Fall 2026` (casual; Q1 Winter … Q4 Fall) |
| `OfYear` | `the 50th Thursday of 2026` |
| `OfWeek` | `Thursday of week 50, 2026` |
| `Display` | `Thursday · week 50 · Q4` (leap week: `Thursday · leap week`) |

`parseWords` reads every style but `Display` back to `(weekYear, day)`, strictly: exact casing and
spacing, the right ordinal suffix, and a day that exists (`"Autumn"` is accepted for Fall).
Recurrences: `nthWeekdayOfQuarter 2026 4 11 4` is day 346 (n may be −1…−13 to count from the end;
every quarter has 13 weeks, so the answer is the same every year), `nthWeekdayOfYear 2026 50 4` is day
346, and `nextQuarterly 3 1 t` is the start of the next third Monday of a quarter after `t`.

## `weekYear` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately nothing called
`year` in this module — use `weekYear`, and convert to and from other calendars through the instant
(`fromUTCTime`, `toUTCTime`, `toDay`), never by copying the year number.

## Adapters

| Haskell type | From EMT | To EMT | Notes |
|---|---|---|---|
| `Data.Time.Clock.UTCTime` | `toUTCTime` (exact) | `fromUTCTime`, `getCurrentInstant` | A `UTCTime` has picosecond resolution; to EMT floors to the nanosecond. |
| `Data.Time.Calendar.Day` | `toDay` (the UTC day) | `fromDay` (start of that day) | A `Day` *is* a Modified Julian Day number, so `toDay` is `mjdDay`. |
| `NominalDiffTime` | `toNominalDiffTime` (exact) | `fromNominalDiffTime` (floors) | For durations in nanoseconds. |
| `Integer` Unix nanoseconds | `unixNanos` | `fromUnixNanos` | The representation itself; unbounded. |
| `String` | `stamp`, `dateStamp`, `restricted`, `urlStamp`, `shortStamp`, `timeOfDay`, `clockFace`, `mjd`, `spokenInstant`, total `formatInstant` | `parseInstant`, `parseUrl`, `parseTime` | Fractions truncated, 0–18 digits; 18-digit stamps round-trip exactly. |
| `Show` | `show t` → `2026@346.534` | `parseInstant` | The shortest stamp that parses back to exactly the same instant. It is a stamp, not Haskell syntax; there is no `Read`. |
| dates in words | `dateInWords`, `instantInWords` | `parseWords` | See above. |
| durations as text | `formatDuration Millidays 1 ns` → `Right "62.5md"` | `parseDuration` | `Integer` nanoseconds. |
| `Eq`, `Ord` | derived | — | Sorts; usable as a `Map` key. |

Errors are values: every fallible function returns `Either EmtError`. The shorthand formatters
(`stamp 5 t` and friends) take the precision as a plain `Int` and call `error` if it is outside 0–18;
`formatInstant` is the total version. The supported range is week-years −999,999,999 to 999,999,999,
and there is no floating point in the module.

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host` and e-mail validators accept it. Check `isStamp s` before
classifying text as an address, host or mention, never auto-link a stamp, and in URLs use
`urlStamp 3 t` (`2026%40346.534`) in the path or query — never directly after `//`. Where `@` is
forbidden use `restricted 3 t` (`2026emt346.534`) and nothing else.

## Command-line tool

Building in this repository (with its `cabal.project`) also builds `emt`, a small tool used by the
project's cross-language check: `emt now`, `emt words -style display`, `emt batch`. It is behind the
`cli` flag, off by default, so installing the library does not put an executable on your PATH.

## Licence

MIT OR Apache-2.0, at your option (`LICENSE-MIT`, `LICENSE-APACHE`, both in the package).

See [STATUS.md](https://github.com/wrodenbusch/metric-time/blob/main/libs/haskell/STATUS.md) for
exactly what has been tested, and <https://earthmetrictime.org> for the project.
