# emt — Earth Metric Time for Go

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This package converts
between Go's `time.Time` and EMT, formats and strictly parses every written form of the
[specification](../../SPEC.md), and has no dependencies outside the standard library.

## Install

```sh
go get earthmetrictime.com/go/emt        # requires Go 1.22 or later
go install earthmetrictime.com/go/emt/cmd/emt@latest   # optional command-line tool
```

(Not yet published; until it is, use a `replace` directive pointing at this directory.)

## Example

```go
i := emt.FromTime(time.Now())            // or emt.Now()
fmt.Println(i)                           // 2026@346.53412   (5 fraction digits)
fmt.Println(i.Stamp(3), i.TimeOfDay(3))  // 2026@346.534 534emt
j, err := emt.Parse("2026@346.534")      // strict; the earliest instant in the interval
fmt.Println(j.Time(), j.WeekYear(), j.Day(), err)
```

More runnable examples are in [`example_test.go`](example_test.go) and under `go doc`.

## `WeekYear` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately no `Year()`
method — use `WeekYear()`, and convert to and from other calendars through the instant
(`FromTime` / `Time`), never by copying the year number. Days, weeks, weekdays (`0` = Monday) and
quarters all count from 0.

## Adapters

| Go type / interface | From EMT | To EMT | Notes |
|---|---|---|---|
| `time.Time` | `i.Time()` (UTC) | `emt.FromTime(t)` | Exact. The location is irrelevant. |
| `time.Duration` | `i.Sub(j)` | `i.Add(d)` | `emt.Day`, `emt.Milliday`, `emt.Microday` constants; `FormatDuration` writes `62.5md`, `ParseDuration` reads it (`ParseBigDuration` beyond 292 years). |
| `int64` Unix nanoseconds | `i.UnixNano()` → `(ns, ok)` | `emt.FromUnixNano(ns)` | `ok` is false outside 1677–2262. |
| `*big.Int` Unix nanoseconds | `i.BigUnixNano()` | `emt.FromBigUnixNano(n)` | Any instant in range. |
| `fmt.Stringer` | `i.String()` | — | The stamp with 5 fraction digits. |
| `encoding.TextMarshaler` / `TextUnmarshaler` | `MarshalText` | `UnmarshalText` | 18-digit stamp; exact round trip. |
| `encoding/json` | via `MarshalText` | via `UnmarshalText` | A JSON string; works as a map key. |
| `database/sql` `driver.Valuer` / `sql.Scanner` | `Value()` → `time.Time` | `Scan(time.Time \| string \| []byte)` | Stored as the native timestamp. |
| pgx v5 (PostgreSQL) | [`emtpgx`](emtpgx/) `Timestamptz`, `UnixNano` | same | Separate module, so the core stays dependency-free. Tested against a real PostgreSQL. |
| GORM | [`emtgorm`](emtgorm/) `Instant`, `UnixNano` | same | Separate module. Tested against a real PostgreSQL. |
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

See [STATUS.md](STATUS.md) for exactly what has been tested.
