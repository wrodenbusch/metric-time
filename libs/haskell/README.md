# earthmetrictime — Earth Metric Time for Haskell

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This package
provides an `Instant` type over `Integer` nanoseconds, adapters for the `time` package, and formats
and strictly parses every written form of the [specification](../../SPEC.md). It depends only on
`base` and `time`, both of which ship with GHC.

## Install

```cabal
-- not on Hackage; in cabal.project, from a checkout of the repository:
packages: libs/haskell
-- then in your .cabal file:
build-depends: earthmetrictime
```

## Example

```haskell
import EarthMetricTime
import Data.Time.Clock (getCurrentTime)

main :: IO ()
main = do
  let Right t = parseInstant "2026@346.534"             -- strict; Left SyntaxError / OutOfRange otherwise
  putStrLn (unwords [stamp 5 t, stamp 3 t, timeOfDay 3 t])   -- 2026@346.53400 2026@346.534 534emt
  print (weekYear (fields t), day (fields t), weekday (fields t))   -- (2026,346,3)   weekday 0 = Monday
  print (toUTCTime t)                                    -- 2026-12-10 12:48:57.6 UTC
  getCurrentTime >>= print . fmap (stamp 5) . fromUTCTime     -- or getCurrentInstant
```

## `weekYear` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately nothing called
`year` in this module — use `weekYear`, and convert to and from other calendars through the instant
(`fromUTCTime`, `toUTCTime`, `toDay`), never by copying the year number. Days, weeks, weekdays (0 =
Monday) and quarters all count from 0.

## Adapters

| Haskell type | From EMT | To EMT | Notes |
|---|---|---|---|
| `Data.Time.Clock.UTCTime` | `toUTCTime` (exact) | `fromUTCTime`, `getCurrentInstant` | A `UTCTime` has picosecond resolution; to EMT floors to the nanosecond. |
| `Data.Time.Calendar.Day` | `toDay` (the UTC day) | `fromDay` (start of that day) | A `Day` *is* a Modified Julian Day number, so `toDay` is `mjdDay`. |
| `NominalDiffTime` | `toNominalDiffTime` (exact) | `fromNominalDiffTime` (floors) | For durations in nanoseconds. |
| `Integer` Unix nanoseconds | `unixNanos` | `fromUnixNanos` | The representation itself; unbounded. |
| `String` | `stamp`, `dateStamp`, `restricted`, `urlStamp`, `shortStamp`, `timeOfDay`, `clockFace`, `mjd`, `spokenInstant`, total `formatInstant` | `parseInstant`, `parseUrl`, `parseTime` | Fractions truncated, 0–18 digits; 18-digit stamps round-trip exactly. |
| `Show` | `show t` → `2026@346.534` | `parseInstant` | The shortest stamp that parses back to exactly the same instant. |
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

See [STATUS.md](STATUS.md) for exactly what has been tested.
