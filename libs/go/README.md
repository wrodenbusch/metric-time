# emt — Earth Metric Time for Go

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This package converts
between Go's `time.Time` and EMT, formats and strictly parses every written form of the
[specification](https://github.com/wrodenbusch/metric-time/blob/main/SPEC.md), and has no dependencies outside the standard library.

## Install

Not yet published. Once it is, these are the commands (see [RELEASING.md](RELEASING.md)):

```sh
go get earthmetrictime.org/go/emt        # requires Go 1.22 or later
go install earthmetrictime.org/go/emt/cmd/emt@latest   # optional command-line tool
```

Through the default module proxy any Go from 1.22 works. Fetching directly from the repository
(`GOPROXY=direct`, or the module listed in `GOPRIVATE`) needs Go 1.25 or later, because the module
lives in a subdirectory of the repository.

## Example

```go
i := emt.FromTime(time.Now())            // or emt.Now()
fmt.Println(i)                           // 2026@346.53412   (5 fraction digits)
fmt.Println(i.Stamp(3), i.TimeOfDay(3))  // 2026@346.534 534emt
j, err := emt.Parse("2026@346.534")      // strict; the earliest instant in the interval
fmt.Println(j.Time(), j.WeekYear(), j.Day(), err)
fmt.Println(j.Words(emt.StyleDisplay))   // Thursday · week 50 · Q4
```

More runnable examples are in [`example_test.go`](example_test.go) and under `go doc`.

## `WeekYear` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately no `Year()`
method — use `WeekYear()`, and convert to and from other calendars through the instant
(`FromTime` / `Time`), never by copying the year number.

## Weeks, quarters and dates in words

The day number counts from 0 (it measures days elapsed). For arithmetic, `Week()`, `Weekday()`
(`0` = Monday) and `Quarter()` count from 0 as well. For display, use the 1-based labels, which match
ISO 8601 and everyday usage (SPEC §3a):

```go
l := i.Labels()   // or emt.DayLabels(2026, 346)
// l.ISOWeek 50, l.ISOWeekday 4 (1 = Monday), l.WeekdayName "Thursday",
// l.QuarterNumber 4 and l.WeekOfQuarter 11 (both 0 in the leap week, days 364-370), l.LeapWeek,
// l.Moon 13 and l.DayOfMoon 11 (optional four-week moons; also 0 in the leap week)
```

Moons are an optional month-sized label: 13 moons of 28 days, each beginning on a Monday, so
`emt.Words(2026, 346, emt.StyleMoon)` is "moon 13, day 11, 2026". Quarters stay the primary division,
and the two are never mixed in one date.

`Words` writes a date out in English, in the spec's exact wording; `ParseWords` reads those forms
back strictly (exact casing, spacing and ordinal suffix; "Autumn" is accepted for "Fall"):

| Style | 2026@346 | 2026@367 (leap week) |
|---|---|---|
| `StyleDay` | 2026 day 346 | 2026 day 367 |
| `StyleQuarter` | the 11th Thursday of Q4 2026 | leap Thursday 2026 |
| `StyleSeason` | the 11th Thursday of Fall 2026 | leap Thursday 2026 |
| `StyleYear` | the 50th Thursday of 2026 | the 53rd Thursday of 2026 |
| `StyleWeek` | Thursday of week 50, 2026 | Thursday of week 53, 2026 |
| `StyleMoon` | moon 13, day 11, 2026 | leap Thursday 2026 |
| `StyleDisplay` | Thursday · week 50 · Q4 | Thursday · leap week |

Every quarter is exactly 13 weeks, so "every third Monday of the quarter" falls on days 014, 105,
196 and 287 every year. `NthWeekdayOfQuarter(weekYear, quarter, n, isoWeekday)` (n = 1…13, or
−1…−13 from the end), `NthWeekdayOfYear(weekYear, n, isoWeekday)` and
`NextQuarterly(after, n, isoWeekday)` compute such recurrences.

## Durations

The five units of SPEC §3b are `time.Duration` constants, so ordinary Go arithmetic works:
`emt.Day` (24 h), `emt.Deciday` (2 h 24 min), `emt.Centiday` (14 min 24 s), `emt.Milliday` (86.4 s)
and `emt.Microday` (86.4 ms). Read a clock digit by digit: `.534` is 5 deci, 3 centi, 4 milli.

```go
d, _ := emt.ParseDuration("2cd")                                    // 28m48s; also d, dd, md, ud
s, _ := emt.FormatDuration(2*emt.Centiday, emt.Centidays, 0)        // "2cd"
w, _ := emt.DurationWords(30*time.Minute, emt.AutoUnit, emt.DurationShort, 0)   // "2 centi"
f, _ := emt.DurationWords(30*time.Minute, emt.Centidays, emt.DurationFormal, 2) // "2.08 centidays"
back, _ := emt.ParseDurationWords("1 deciday")                      // 2h24m0s
```

The short style is the everyday one (deci, centi, milli, micro, with no plural); the formal style
says decidays, centidays and so on. Numbers are truncated, never rounded, and the singular is used
only for exactly 1 or −1.

## Adapters

| Go type / interface | From EMT | To EMT | Notes |
|---|---|---|---|
| `time.Time` | `i.Time()` (UTC) | `emt.FromTime(t)` | Exact. The location is irrelevant. |
| `time.Duration` | `i.Sub(j)` | `i.Add(d)` | `emt.Day`, `emt.Deciday`, `emt.Centiday`, `emt.Milliday`, `emt.Microday` constants; `FormatDuration` writes `2cd` or `62.5md`, `ParseDuration` reads it (`ParseBigDuration` beyond 292 years); `DurationWords` / `ParseDurationWords` for "2 centi". |
| `int64` Unix nanoseconds | `i.UnixNano()` → `(ns, ok)` | `emt.FromUnixNano(ns)` | `ok` is false outside 1677–2262. |
| `*big.Int` Unix nanoseconds | `i.BigUnixNano()` | `emt.FromBigUnixNano(n)` | Any instant in range. |
| `fmt.Stringer` | `i.String()` | — | The stamp with 5 fraction digits. |
| `encoding.TextMarshaler` / `TextUnmarshaler` | `MarshalText` | `UnmarshalText` | 18-digit stamp; exact round trip. |
| `encoding/json` | via `MarshalText` | via `UnmarshalText` | A JSON string; works as a map key. |
| `database/sql` `driver.Valuer` / `sql.Scanner` | `Value()` → `time.Time` | `Scan(time.Time \| string \| []byte)` | Stored as the native timestamp. Text may be an EMT string or timestamp text (`2026-12-10 20:41:48.123456`, RFC 3339). |
| pgx v5 (PostgreSQL) | [`emtpgx`](emtpgx/) `Timestamptz`, `UnixNano` | same | Separate module (Go 1.25+), so the core stays dependency-free. Its tests run against a real PostgreSQL when `EMT_TEST_DATABASE_URL` is set. |
| GORM | [`emtgorm`](emtgorm/) `Instant`, `UnixNano` | same | Separate module (Go 1.25+). Same database tests. |
| `log/slog` `LogValuer` | `LogValue()` | — | A group `{iso: RFC 3339, emt: stamp}` (SPEC §4.3). |
| `time.Weekday` | `i.GoWeekday()` | — | `i.Weekday()` itself is 0 = Monday. |

**Exactness.** A stamp names an interval, and `Parse` returns the earliest nanosecond inside it. With
14 or more fraction digits that is the original instant, so the 18-digit text and JSON forms
round-trip exactly; shorter stamps (`i.Stamp(3)`) are readings and parse to the start of the
millidays they name. `Value()` still returns a `time.Time`, so that databases store, sort and index a
native timestamp.

## Range and representation

`Instant` is a comparable value type holding a Unix day number and the nanoseconds of that day, so it
is not limited to the 1677–2262 range of `int64` nanoseconds: it covers week-years −999,999,999 to
999,999,999. `Add`, `AddDays` and `Sub` saturate rather than wrap (like `time.Time.Sub`). Formatting
methods take 0–18 fraction digits and truncate, never round.

## Spoken form

`Spoken(534)` / `i.Spoken()` gives the English reading, "five thirty-four E M T" (SPEC §3).

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host`, and `net/mail.ParseAddress` accepts it. Check
`emt.IsStamp(s)` before classifying text as an address, host or mention, never auto-link a stamp, and
in URLs use `i.URL(3)` (`2026%40346.534`) in the path or query — never directly after `//`. Where `@`
is forbidden use `i.Restricted(3)` (`2026emt346.534`) and nothing else.

## Errors

Parsing functions return a `*emt.ParseError` that names the input and wraps `emt.ErrSyntax`
(malformed) or `emt.ErrRange` (well formed, but no such day or out of range). Test with
`errors.Is(err, emt.ErrSyntax)`.

## Licence

MIT OR Apache-2.0, at your option (`LICENSE-MIT`, `LICENSE-APACHE`).

See [STATUS.md](STATUS.md) for exactly what has been tested.
