# EarthMetricTime — Earth Metric Time for Elixir

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This library
converts `DateTime`, `NaiveDateTime` and `Date` to and from EMT and formats and strictly parses every
written form of the [specification](https://github.com/wrodenbusch/metric-time/blob/main/SPEC.md), including dates in words ("the
11th Thursday of Q4 2026"); it has no required dependencies (Ecto and Jason support compile in only
if your application uses them).

## Install

```elixir
# mix.exs
def deps do
  [{:earth_metric_time, "~> 0.1"}]
end
```

The package is **not yet published** to Hex; the line above is the one that will work once it is.
Until then, depend on a checkout of the repository:
`{:earth_metric_time, path: "path/to/metric-time/libs/elixir"}`.

Requires Elixir 1.18 or later (for the built-in `JSON` module).

## Example

```elixir
t = EarthMetricTime.from_datetime(DateTime.utc_now())      # or EarthMetricTime.now()
"#{t}"                                                     # "2026@346.53412"
{:ok, t} = EarthMetricTime.parse("2026@346.534")           # strict; {:error, :invalid_format | :out_of_range}
{EarthMetricTime.stamp(t, 3), EarthMetricTime.time(t)}     # {"2026@346.534", "534emt"}
EarthMetricTime.words(t, :display)                         # "Thursday · week 50 · Q4"
EarthMetricTime.words(t)                                   # "the 11th Thursday of Q4 2026"
```

With `import EarthMetricTime.Sigil` you can write literals that are checked at compile time and that
`inspect/1` prints back: `~E[2026@346.534]`. The sigil lives in its own module, to be imported on
purpose, because older Phoenix versions used `~E` for templates.

## `week_year` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately no `year`
function — use `week_year/1`, and convert to and from other calendars through the instant
(`from_datetime/1`, `to_datetime/1`), never by copying the year number.

## Day numbers count from 0, labels from 1

A day number is a measurement (days elapsed), so `day/1` counts from 0: 2026@000 is the first day.
Weeks, weekdays and quarters are labels and count from 1 for display, like every calendar's:
`iso_week/1` (1–53, the ISO 8601 week), `iso_weekday/1` (1 = Monday, as in `Date.day_of_week/1`),
`quarter_number/1` (1–4), `week_of_quarter/1` (1–13) and `weekday_name/1`; `labels/1` returns them
all. The leap week (days 364–370 of a long year) belongs to no quarter: its `quarter_number` is
`nil`. The 0-based `week/1`, `weekday/1` and `quarter/1` are kept for arithmetic.

A week-year can also be divided into 13 optional four-week **moons**, as an alternative to
quarters for people who want a month-sized unit: `moon/1` (1–13) and `day_of_moon/1` (1–28), also
in `labels/1`. Every moon begins on a Monday. The leap week belongs to no moon, so both are `nil`
there.

## Dates in words and recurrences

```elixir
t = ~E[2026@346]                                   # with import EarthMetricTime.Sigil
EarthMetricTime.words(t, :day)                     # "2026 day 346"
EarthMetricTime.words(t, :quarter)                 # "the 11th Thursday of Q4 2026" (the default)
EarthMetricTime.words(t, :season)                  # "the 11th Thursday of Fall 2026"
EarthMetricTime.words(t, :year)                    # "the 50th Thursday of 2026"
EarthMetricTime.words(t, :week)                    # "Thursday of week 50, 2026"
EarthMetricTime.words(t, :moon)                    # "moon 13, day 11, 2026"
EarthMetricTime.words({2026, 367})                 # "leap Thursday 2026"
EarthMetricTime.parse_words("leap Thursday 2026")  # {:ok, {2026, 367}}; strict, not natural language
EarthMetricTime.nth_weekday_of_quarter(2026, 4, -1, 5)   # {:ok, 361}: the last Friday of Q4
EarthMetricTime.nth_weekday_of_year(2026, 50, 4)         # {:ok, 346}
EarthMetricTime.next_quarterly(t, 3, 1)            # {:ok, ~E[2027@014]}: next "third Monday of the quarter"
```

Season names (Q1 Winter … Q4 Fall; "Autumn" is read too) are for casual use; use Q1–Q4 in
contracts, schedules and software. English only in this version.

## Durations

Durations are integer nanoseconds, written in decimal days and their parts (SPEC §3b). The five
units are constants: `day_ns/0`, `deciday_ns/0` (2 h 24 min), `centiday_ns/0` (14 min 24 s),
`milliday_ns/0` (86.4 s) and `microday_ns/0`; `units/0` lists them.

```elixir
half_hour = 1_800_000_000_000
EarthMetricTime.format_duration(half_hour, :cd, 0)                # "2cd"
EarthMetricTime.parse_duration("2cd")                              # {:ok, 1_728_000_000_000}
EarthMetricTime.duration_words(half_hour)                          # "2 centi" (unit chosen automatically)
EarthMetricTime.duration_words(half_hour, style: :formal)          # "2 centidays"
EarthMetricTime.parse_duration_words("1 deciday")                  # {:ok, 8_640_000_000_000}
EarthMetricTime.add(~E[2026@346.534], 2, :centiday)                # ~E[2026@346.554]
```

The everyday names deci, centi, milli and micro have no plural ("back in two centi"); the formal
names do. The singular is used only for exactly 1 or -1.

## Adapters

| Elixir type | From EMT | To EMT | Notes |
|---|---|---|---|
| `DateTime` | `to_datetime/1`, `to_datetime!/1` (UTC) | `from_datetime/1` | To EMT is exact, whatever the time zone. From EMT floors to microseconds and is `{:error, :out_of_range}` outside years −9999…9999. |
| `NaiveDateTime` | `to_naive/1` | `from_datetime/1` | Taken as UTC. |
| `Date` | `to_date/1` (the UTC day) | `from_datetime/1` (start of that day) | |
| integer Unix nanoseconds | `t.unix_ns`, `unix_ns/1` | `from_unix_ns/1`, `from_unix_ns!/1` | the representation itself; integers are unbounded |
| `String.Chars` | `to_string(t)`, `"#{t}"` | — | the stamp with 5 fraction digits |
| `Inspect` / `~E` sigil | `inspect(t)` → `~E[2026@346.534]` | `~E[…]` | the shortest stamp that parses back to exactly the same instant (at most 14 digits) |
| `JSON.Encoder` | `JSON.encode!(t)` | `parse/1` on the decoded string | the 18-digit stamp, which round-trips exactly |
| `Ecto.Type` (optional dep) | `EarthMetricTime.Ecto.Instant` → `:utc_datetime_usec` (`timestamptz`) | same; `cast/1` also takes stamps typed into forms | microseconds, floored; years −9999…9999 |
| `Ecto.Type` (optional dep) | `EarthMetricTime.Ecto.UnixNanos` → `bigint` | same | exact nanoseconds, 1677–2262 |
| `Jason.Encoder` (optional dep) | `Jason.encode!(t)` | `parse/1` on the decoded string | the 18-digit stamp, exact |
| `Enum.sort/2`, `Enum.max/2` | `compare/2` | — | `Enum.sort(list, EarthMetricTime)` |
| durations | `format_duration(ns, :md, 1)` → `"62.5md"` (also `:d`, `:dd`, `:cd`, `:ud`), `duration_words/2`, `diff/2` | `parse_duration/1`, `parse_duration_words/1`, `add(t, 250, :milliday)` | integer nanoseconds; units `:nanosecond … :second`, `:microday`, `:milliday`, `:centiday`, `:deciday`, `:day`, `:week` |

Written forms: `stamp/2`, `date/1`, `restricted/2`, `url/2`, `short/2`, `time/2`, `clock/2`, `mjd/2`,
`spoken/1`, `words/2`; parsers `parse/1`, `parse!/1`, `parse_url/1`, `parse_time/1`, `parse_words/1`. Fractions are truncated,
never rounded, with 0–18 digits; the supported range is week-years −999,999,999 to 999,999,999.

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host`, and `URI.parse("http://2026@046.534/")` reads it as a
user and a host. Check `EarthMetricTime.stamp?/1` before classifying text as an address, host or
mention, never auto-link a stamp, and in URLs use `url/2` (`2026%40346.534`) in the path or query —
never directly after `//`. Where `@` is forbidden use `restricted/2` (`2026emt346.534`) and nothing
else.

In logs, keep ISO 8601 in the log timestamp and carry the stamp as a metadata field. In Phoenix
templates, render `to_string(t)` (there is no `Phoenix.HTML.Safe` implementation yet), ideally
inside `<time datetime="…">`.

## Licence and status

Dual-licensed under the [MIT](https://github.com/wrodenbusch/metric-time/blob/main/libs/elixir/LICENSE-MIT) or
[Apache 2.0](https://github.com/wrodenbusch/metric-time/blob/main/libs/elixir/LICENSE-APACHE) licence, at your option; both texts ship in
the package. See [STATUS.md](https://github.com/wrodenbusch/metric-time/blob/main/libs/elixir/STATUS.md) for exactly what has been tested,
and the [changelog](https://github.com/wrodenbusch/metric-time/blob/main/libs/elixir/CHANGELOG.md).
