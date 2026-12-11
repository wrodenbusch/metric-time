# Earth Metric Time for Clojure

Earth Metric Time (EMT) writes any instant as a week-year, a day number and the decimal fraction of the
UTC day elapsed, as in `2026@346.534`. This is a small namespace of plain functions, a protocol and a
tagged literal over the Java library `org.earthmetrictime/emt`; the calendar arithmetic is not
re-implemented here.

## Install

**Not yet published.** Once 0.1.0 is on Clojars (and the Java library `org.earthmetrictime/emt` 0.1.0 on
Maven Central), this will work:

```clojure
;; deps.edn
{:deps {org.earthmetrictime/emt-clj {:mvn/version "0.1.0"}}}
;; Leiningen: [org.earthmetrictime/emt-clj "0.1.0"]
```

Until then, install the Java library into your local Maven repository and use this directory directly:

    (cd libs/java && mvn -DskipTests -pl emt -am install)

```clojure
{:deps {org.earthmetrictime/emt-clj {:local/root "path/to/libs/clojure"}}}
```

Clojure 1.11 or later. Tested on JDK 8, 11 and 21.

## Example

```clojure
(require '[earthmetrictime.core :as emt])

(emt/stamp (java.time.Instant/now) 3)          ;=> "2026@346.534"
(emt/fields (emt/parse "2026@346.534"))        ;=> {:week-year 2026, :day 346, :ns-of-day 46137600000000, ...}
(emt/time-alone #emt/instant "2026@346.534")   ;=> "534emt"
(emt/words (emt/parse "2026@346") :display)    ;=> "Thursday · week 50 · Q4"
(emt/words (emt/parse "2026@346") :moon)       ;=> "moon 13, day 11, 2026"
(emt/parse-duration "2cd")                     ;=> 1728000000000N  (2 centidays, in ns)
(emt/duration-words (* 2 emt/CENTIDAY))        ;=> "2 centi"   ({:style :formal} gives "2 centidays")
(sort [(emt/emt 2027 0) (emt/emt 2026 346)])   ; EmtInstant is Comparable
```

## `:week-year`, never `:year`

The year number is the ISO 8601 week-numbering year. It differs from the Gregorian year on a few days
around most New Years: `(emt/date (java.time.Instant/parse "2027-01-01T00:00:00Z"))` is `"2026@368"`.
`fields` has `:week-year` and deliberately no `:year`; convert to other calendars through the instant
(`emt/to-instant`), never by copying the year number.

The day number counts from 0 (it measures days elapsed), and so do the arithmetic fields `:week`,
`:weekday` (0 = Monday) and `:quarter`. For display, weeks, weekdays and quarters are labels counted from
1: `labels` gives `{:iso-week 50 :iso-weekday 4 :quarter-number 4 :week-of-quarter 11 :weekday-name
"Thursday" :leap-week? false}` for 2026@346 ("Thursday · week 50 · Q4").

## Functions

Every function taking an instant accepts anything that satisfies `ToEmt`:

| Type | Notes |
|---|---|
| `org.earthmetrictime.EmtInstant` | the value type; immutable, `Comparable`, nanosecond resolution |
| `java.time.Instant`, `OffsetDateTime`, `ZonedDateTime` | exact |
| `java.util.Date` | milliseconds |
| a bare number | **not accepted** — say which: `(emt/of-epoch-millis ms)` or `(emt/of-unix-nanos n)` (long, BigInt or BigInteger) |

| Purpose | Function |
|---|---|
| Convert | `to-emt`, `to-instant`, `unix-nanos` (a BigInt), `of-epoch-millis`, `of-unix-nanos`, `of-mjd-day`, `emt` (`week-year day [ns-of-day]`), `now` |
| Fields | `fields` → `{:week-year :day :ns-of-day :weekday :week :quarter :leap-week? :long-year? :mjd-day}`; also `week-year`, `day`, `ns-of-day`, `weekday`, `week`, `quarter`, `leap-week?`, `long-year?`, `mjd-day` |
| Display labels (from 1) | `labels`; also `iso-week`, `iso-weekday`, `weekday-name`, `quarter-number`, `week-of-quarter`, `moon` (1–13), `day-of-moon` (1–28) (the last four nil in the leap week) |
| Dates in words | `words` (`x [style]`, style `:quarter` default, `:season`, `:year`, `:week`, `:day`, `:moon`, `:display`), `parse-words`, `try-parse-words` |
| Recurrences | `nth-weekday-of-quarter` (`week-year quarter-number n iso-weekday`; n 1–13 or −1…−13), `nth-weekday-of-year` (`week-year n iso-weekday`), `next-quarterly` (`x n iso-weekday`); iso-weekday is 1–7 or a `java.time.DayOfWeek` |
| Written forms | `stamp` (digits 0–18, default 5), `date`, `time-alone` (default 3), `mjd`, `restricted`, `url-form`, `short-form`, `clock`, `spoken` |
| Parse | `parse`, `try-parse` (nil instead of an exception, for any CharSequence; nil for a non-string), `parse-url`, `parse-time` (→ nanoseconds of day) |
| Arithmetic | `plus-days`, `plus-weeks`, `plus-nanos`, `plus-years` (`:clamp` default, or `:error`), `nanos-between`, `before?`, `after?`, and `compare`/`sort` directly |
| Durations | `format-duration` (`nanos [unit :d/:dd/:cd/:md/:ud] [digits]`), `parse-duration` (→ BigInt nanoseconds); constants `DAY`, `DECIDAY` (2 h 24 min), `CENTIDAY` (14 min 24 s), `MILLIDAY` (86.4 s), `MICRODAY` (86.4 ms) in integer nanoseconds |
| Durations in words | `duration-words` (`nanos [{:unit :auto :style :short :digits 0}]`): "2 centi" (short; no plural except days) or "2 centidays" (`:formal`), singular only for exactly 1/−1, `:auto` = the largest unit holding one whole; `parse-duration-words` (strict, → BigInt) |

Styles of `words` for 2026@346: `:day` "2026 day 346", `:quarter` "the 11th Thursday of Q4 2026", `:season`
"the 11th Thursday of Fall 2026", `:year` "the 50th Thursday of 2026", `:week` "Thursday of week 50, 2026",
`:display` "Thursday · week 50 · Q4", `:moon` "moon 13, day 11, 2026" (13 optional moons of 28 days, each
starting on a Monday). In the leap week `:quarter`, `:season` and `:moon` write "leap Thursday 2026".
`parse-words` reads every style but `:display` strictly and returns 00:00 UTC of that day. English only.

## The `#emt/instant` tag

An `EmtInstant` prints as `#emt/instant "2026@346.534000000000000000"`. It has 18 digits, so reading it back gives exactly the
same instant. `data_readers.clj` registers `#emt/instant`. The reader function lives in `earthmetrictime.core`, so
load that namespace before reading such a literal. For EDN: `(clojure.edn/read-string {:readers emt/data-readers} s)`.

Only the namespace-qualified tag is registered, because tags without a namespace are reserved for Clojure and edn.
If you want the short `#emt` at your own REPL, opt in there:
`(set! *data-readers* (assoc *data-readers* 'emt #'emt/read-emt))`. Do not persist data written with it.

Integer arguments must be integers. A double, ratio or decimal is refused with an `IllegalArgumentException`, never
truncated: `(emt/plus-days t 1.9)` and `(emt/of-unix-nanos 1.5e18)` both throw. No floating point is produced anywhere.

The protocol is not extended to `java.time.LocalDate`. A date is not an instant. Pick the instant yourself
(e.g. `(.toInstant (.atStartOfDay d java.time.ZoneOffset/UTC))`).

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host`. Do not pass stamps to e-mail validators or linkifiers, never put
one directly after `//` in a URL (use `emt/url-form`, which writes `%40`), and where `@` is forbidden use
`emt/restricted` and nothing else.

## Licence

Licensed under either of the MIT licence (`LICENSE-MIT`) or the Apache License 2.0 (`LICENSE-APACHE`), at
your option. Both texts are inside the jar, under `META-INF/`.

Source: https://github.com/wrodenbusch/metric-time · Website: https://earthmetrictime.org

See `STATUS.md` for what has been tested.
