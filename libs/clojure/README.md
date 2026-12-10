# Earth Metric Time for Clojure

Earth Metric Time (EMT) writes any instant as a week-year, a day number and the decimal fraction of the
UTC day elapsed, as in `2026@346.534`. This is a small namespace of plain functions, a protocol and a
tagged literal over the Java library `com.earthmetrictime/emt`; the calendar arithmetic is not
re-implemented here.

## Install

Not published yet. Install the Java library into your local Maven repository, then use this directory as a
local dependency:

    (cd libs/java && mvn -DskipTests -pl emt -am install)

```clojure
;; deps.edn
{:deps {com.earthmetrictime/emt-clj {:local/root "path/to/libs/clojure"}}}
```

(`mvn install` in this directory also builds a source jar, `com.earthmetrictime/emt-clj 0.1.0-SNAPSHOT`.)
Clojure 1.11 or later, Java 11 or later.

## Example

```clojure
(require '[earthmetrictime.core :as emt])

(emt/stamp (java.time.Instant/now) 3)          ;=> "2026@346.534"
(emt/fields (emt/parse "2026@346.534"))        ;=> {:week-year 2026, :day 346, :ns-of-day 46137600000000, ...}
(emt/time-alone #emt "2026@346.534")           ;=> "534emt"
(sort [(emt/emt 2027 0) (emt/emt 2026 346)])   ; EmtInstant is Comparable
```

## `:week-year`, never `:year`

The year number is the ISO 8601 week-numbering year. It differs from the Gregorian year on a few days
around most New Years: `(emt/date (java.time.Instant/parse "2027-01-01T00:00:00Z"))` is `"2026@368"`.
`fields` has `:week-year` and deliberately no `:year`; convert to other calendars through the instant
(`emt/to-instant`), never by copying the year number. Days, weeks, weekdays and quarters count from 0;
weekday 0 is Monday.

## Functions

Every function taking an instant accepts anything that satisfies `ToEmt`:

| Type | Notes |
|---|---|
| `com.earthmetrictime.EmtInstant` | the value type; immutable, `Comparable`, nanosecond resolution |
| `java.time.Instant`, `OffsetDateTime`, `ZonedDateTime` | exact |
| `java.util.Date` | milliseconds |
| a bare number | **not accepted** — say which: `(emt/of-epoch-millis ms)` or `(emt/of-unix-nanos n)` (long, BigInt or BigInteger) |

| Purpose | Function |
|---|---|
| Convert | `to-emt`, `to-instant`, `unix-nanos` (a BigInt), `of-epoch-millis`, `of-unix-nanos`, `emt` (`week-year day [ns-of-day]`), `now` |
| Fields | `fields` → `{:week-year :day :ns-of-day :weekday :week :quarter :leap-week? :long-year? :mjd-day}`; also `week-year`, `day`, `ns-of-day`, `weekday`, `week`, `quarter`, `leap-week?`, `long-year?`, `mjd-day` |
| Written forms | `stamp` (digits 0–18, default 5), `date`, `time-alone` (default 3), `mjd`, `restricted`, `url-form`, `short-form`, `clock`, `spoken` |
| Parse | `parse`, `try-parse` (nil instead of an exception), `parse-url`, `parse-time` (→ nanoseconds of day) |
| Arithmetic | `plus-days`, `plus-weeks`, `plus-nanos`, `plus-years` (`:clamp` default, or `:error`), `nanos-between`, `before?`, `after?`, and `compare`/`sort` directly |
| Durations | `format-duration` (`nanos [unit :d/:md/:ud] [digits]`), `parse-duration` (→ BigInt nanoseconds) |

An `EmtInstant` prints as `#emt "2026@346.534000000000000000"` (18 digits, so reading it back gives exactly
the same instant). `data_readers.clj` registers `#emt` and `#emt/instant`; the reader function lives in
`earthmetrictime.core`, so that namespace must be loaded before such a literal is read. Unqualified tags
are by convention reserved for Clojure itself — use `#emt/instant` if you prefer to stay inside that convention.
For EDN: `(clojure.edn/read-string {:readers {'emt emt/read-emt}} s)`.

No floating point is accepted or produced anywhere: `(emt/of-unix-nanos 1.5e18)` throws.

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host`. Do not pass stamps to e-mail validators or linkifiers, never put
one directly after `//` in a URL (use `emt/url-form`, which writes `%40`), and where `@` is forbidden use
`emt/restricted` and nothing else.

See `STATUS.md` for what has been tested.
