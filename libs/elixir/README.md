# EarthMetricTime — Earth Metric Time for Elixir

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This library
converts `DateTime`, `NaiveDateTime` and `Date` to and from EMT and formats and strictly parses every
written form of the [specification](../../SPEC.md); it has no required dependencies (Ecto and Jason support compile in only if your application uses them).

## Install

```elixir
# mix.exs — not on Hex; from a checkout of the repository:
{:earth_metric_time, path: "libs/elixir"}
```

Requires Elixir 1.18 or later (for the built-in `JSON` module).

## Example

```elixir
t = EarthMetricTime.from_datetime(DateTime.utc_now())      # or EarthMetricTime.now()
"#{t}"                                                     # "2026@346.53412"
{:ok, t} = EarthMetricTime.parse("2026@346.534")           # strict; {:error, :invalid_format | :out_of_range}
{EarthMetricTime.stamp(t, 3), EarthMetricTime.time(t)}     # {"2026@346.534", "534emt"}
{EarthMetricTime.week_year(t), EarthMetricTime.day(t), EarthMetricTime.weekday(t)}   # {2026, 346, 3}
```

With `import EarthMetricTime.Sigil` you can write literals that are checked at compile time and that
`inspect/1` prints back: `~E[2026@346.534]`. The sigil lives in its own module, to be imported on
purpose, because older Phoenix versions used `~E` for templates.

## `week_year` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately no `year`
function — use `week_year/1`, and convert to and from other calendars through the instant
(`from_datetime/1`, `to_datetime/1`), never by copying the year number. Days, weeks, weekdays (0 =
Monday, unlike `Date.day_of_week/1`) and quarters all count from 0.

## Adapters

| Elixir type | From EMT | To EMT | Notes |
|---|---|---|---|
| `DateTime` | `to_datetime/1`, `to_datetime!/1` (UTC) | `from_datetime/1` | To EMT is exact, whatever the time zone. From EMT floors to microseconds and is `{:error, :out_of_range}` outside years −9999…9999. |
| `NaiveDateTime` | `to_naive/1` | `from_datetime/1` | Taken as UTC. |
| `Date` | `to_date/1` (the UTC day) | `from_datetime/1` (start of that day) | |
| integer Unix nanoseconds | `t.unix_ns`, `unix_ns/1` | `from_unix_ns/1`, `from_unix_ns!/1` | the representation itself; integers are unbounded |
| `String.Chars` | `to_string(t)`, `"#{t}"` | — | the stamp with 5 fraction digits |
| `Inspect` / `~E` sigil | `inspect(t)` → `~E[2026@346.534]` | `~E[…]` | the shortest stamp that parses back to exactly the same instant |
| `JSON.Encoder` | `JSON.encode!(t)` | `parse/1` on the decoded string | the 18-digit stamp, which round-trips exactly |
| `Ecto.Type` (optional dep) | `EarthMetricTime.Ecto.Instant` → `:utc_datetime_usec` (`timestamptz`) | same; `cast/1` also takes stamps typed into forms | microseconds, floored; years −9999…9999 |
| `Ecto.Type` (optional dep) | `EarthMetricTime.Ecto.UnixNanos` → `bigint` | same | exact nanoseconds, 1677–2262 |
| `Jason.Encoder` (optional dep) | `Jason.encode!(t)` | `parse/1` on the decoded string | the 18-digit stamp, exact |
| `Enum.sort/2`, `Enum.max/2` | `compare/2` | — | `Enum.sort(list, EarthMetricTime)` |
| durations | `format_duration(ns, :md, 1)` → `"62.5md"`, `diff/2` | `parse_duration/1`, `add(t, 250, :milliday)` | integer nanoseconds; units `:nanosecond … :second`, `:microday`, `:milliday`, `:day`, `:week` |

Written forms: `stamp/2`, `date/1`, `restricted/2`, `url/2`, `short/2`, `time/2`, `clock/2`, `mjd/2`,
`spoken/1`; parsers `parse/1`, `parse!/1`, `parse_url/1`, `parse_time/1`. Fractions are truncated,
never rounded, with 0–18 digits; the supported range is week-years −999,999,999 to 999,999,999.

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host`, and `URI.parse("http://2026@046.534/")` reads it as a
user and a host. Check `EarthMetricTime.stamp?/1` before classifying text as an address, host or
mention, never auto-link a stamp, and in URLs use `url/2` (`2026%40346.534`) in the path or query —
never directly after `//`. Where `@` is forbidden use `restricted/2` (`2026emt346.534`) and nothing
else.

See [STATUS.md](STATUS.md) for exactly what has been tested.
