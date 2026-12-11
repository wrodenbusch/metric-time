# earthmetrictime (JavaScript / TypeScript)

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This package
converts between that and `Date`, `Temporal`, Luxon, date-fns, Day.js and Moment, and ships a
ticking `<emt-clock>` element.

Written in TypeScript, zero runtime dependencies, ESM + CommonJS + a 26 kB single-file browser
build. Specification: <https://earthmetrictime.org>.

## Install

Not yet published to npm. Once it is, this will be the command:

```
npm install earthmetrictime
```

Until then, build it from a checkout of <https://github.com/wrodenbusch/metric-time>:
`cd libs/js && npm ci && npm run build && npm pack`, then `npm install ./earthmetrictime-0.1.0.tgz`
in your project.

Or, with no build step at all, copy `dist/emt.min.js` next to your page:

```html
<script src="emt.min.js"></script>
<emt-clock></emt-clock>                              <!-- 2026@346.534, ticking -->
<emt-clock form="time" precision="5"></emt-clock>    <!-- 534.12emt -->
<script>
  document.title = EMT.now().stamp(3);               // the global EMT is the class
</script>
```

## Five lines

```js
import { EMT, ms } from "earthmetrictime";

EMT.now().stamp(3);                                   // e.g. '2026@346.534'
ms.stamp(Date.now(), 3);                              // the same, on the fast number path
const t = EMT.fromDate(new Date("2026-12-10T12:48:57.600Z"));
[t.stamp(3), t.time(), t.date(), t.weekYear, t.day, t.weekday]; // => ["2026@346.534", "534emt", "2026@346", 2026, 346, 3]
EMT.parse("2026@346.534").toDate().toISOString();     // => "2026-12-10T12:48:57.600Z"
```

## `weekYear` is not the calendar year

The year in a stamp is the ISO 8601 week-numbering year. Around most New Years it differs from
the Gregorian year, so **nothing in this package is called `year`**; the field is `weekYear`.
Convert through the instant, never by copying the number.

```js
import { EMT } from "earthmetrictime";

const newYear = new Date(Date.UTC(2027, 0, 1));
EMT.fromDate(newYear).stamp(3);                       // => "2026@368.000"
[EMT.fromDate(newYear).weekYear, newYear.getUTCFullYear()]; // => [2026, 2027]
"year" in EMT.fromDate(newYear);                      // => false
```

The fields `day`, `week`, `weekday` and `quarter` count from **0**, for arithmetic (`weekday` 0
is Monday; `quarter` 4 means the leap week, days 364–370 of a long year, which belongs to no
quarter). For display use the 1-based labels below: week 50, Q4, Thursday.

## Weeks, quarters and dates in words

```js
import { EMT, parseWords, nthWeekdayOfQuarter } from "earthmetrictime";

const t = EMT.parse("2026@346.534");
[t.isoWeek, t.isoWeekday, t.quarterNumber, t.weekOfQuarter, t.weekdayName]; // => [50, 4, 4, 11, "Thursday"]
t.words("display");                                   // => "Thursday · week 50 · Q4"
t.words();                                            // => "the 11th Thursday of Q4 2026"
[t.words("year"), t.words("week")];                   // => ["the 50th Thursday of 2026", "Thursday of week 50, 2026"]
[t.words("season"), t.words("day")];                  // => ["the 11th Thursday of Fall 2026", "2026 day 346"]
EMT.parse("2026@367").words();                        // => "leap Thursday 2026"
EMT.parse("2026@367").quarterNumber;                  // => null
[t.moon, t.dayOfMoon, t.words("moon")];               // => [13, 11, "moon 13, day 11, 2026"]
parseWords("the 1st Thursday of Spring 2026");        // => { weekYear: 2026, day: 94 }
EMT.fromWords("Thursday of week 50, 2026").date();    // => "2026@346"
[1, 2, 3, 4].map((q) => nthWeekdayOfQuarter(2027, q, 3, 1)); // => [14, 105, 196, 287]
t.nextQuarterly(-1, 5).date();                        // => "2026@361"
```

Styles are `day`, `quarter` (the default), `season`, `year`, `week`, `moon` and `display`, with exactly
the specification's English wording. `parseWords` / `EMT.fromWords` read those forms strictly
(casing, spacing and the right ordinal suffix; "Autumn" is accepted as well as "Fall") and
throw `EMTParseError` on anything else; free-form language is out of scope. Recurrences:
`nthWeekdayOfQuarter(weekYear, quarterNumber, n, isoWeekday)` with `n` 1–13 or −1…−13 from
the end, `nthWeekdayOfYear(weekYear, n, isoWeekday)`, and `nextQuarterly(afterUnixNs, n,
isoWeekday)` / `t.nextQuarterly(n, isoWeekday)`, the next such day strictly after an instant.
The season names are casual names for quarters, not astronomical seasons; use Q1–Q4 in
software and contracts. Moons are an optional label: thirteen four-week moons (`moon` 1–13,
`dayOfMoon` 1–28, both `null` in the leap week), every one starting on a Monday; quarters stay
the primary division, and the two never mix in one written date.

## Units of duration

A day divides decimally: 1 deci (`dd`) is 2 h 24 min, 1 centi (`cd`) 14 min 24 s, 1 milli (`md`)
86.4 s, 1 micro (`ud`) 0.0864 s. Read a clock digit by digit: `.534` is 5 deci, 3 centi, 4 milli.

```js
import { Duration, CENTIDAY, DURATION_UNITS, durationWords } from "earthmetrictime";

CENTIDAY;                                             // => 864000000000n
DURATION_UNITS.map((u) => u.symbol);                  // => ["d", "dd", "cd", "md", "ud"]
Duration.parse("2cd").equals(Duration.CENTIDAY.times(2)); // => true
Duration.parse("2cd").words();                        // => "2 centi"
Duration.parse("2cd").words("cd", "formal");          // => "2 centidays"
durationWords(30n * 60_000_000_000n);                 // => "2 centi"
new Duration(3n * 3_600_000_000_000n).words();       // => "1 deci"
Duration.parseWords("0.5 days").format("dd", 0);      // => "5dd"
Duration.parse("1.5d").words("d", "short", 1);        // => "1.5 days"
```

The constants `DAY`, `DECIDAY`, `CENTIDAY`, `MILLIDAY` and `MICRODAY` are `bigint` nanoseconds
(also `Duration.DAY` ... as `Duration` values). `formatDuration` and `Duration#format` take any
symbol (`d`, `dd`, `cd`, `md`, `ud`); the default output is still days to three decimals.
`durationWords(ns, unit = "auto", style = "short", precision = 0)` writes the everyday form
("2 centi", no plural for deci/centi/milli/micro) or the formal one ("2 centidays"); `auto` picks
the largest unit holding one whole. The singular appears only for exactly 1 or −1. Its strict
inverse is `parseDurationWords` / `Duration.parseWords`.

## Two paths: exact `bigint`, fast `number`

**`EMT`** is an immutable value holding `bigint` nanoseconds since the Unix epoch. Use it when
you want an object, arithmetic, parsing, or more than millisecond precision.

```js
import { EMT, Duration } from "earthmetrictime";

const t = EMT.parse("2026@346.53412");
t.unixNs;                                             // => 1796906947968000000n
t.fields; // => { weekYear: 2026, day: 346, weekday: 3, week: 49, quarter: 3, leapWeek: false, longYear: true, mjdDay: 61384, nsOfDay: 46147968000000n }
[t.stamp(), t.stamp(3), t.date()];                    // => ["2026@346.53412", "2026@346.534", "2026@346"]
[t.time(), t.time(5), t.clock(), t.short()];          // => ["534emt", "534.12emt", ".534", "@346.534"]
[t.mjd(3), t.restricted(3), t.url(3)];                // => ["mjd61384.534", "2026emt346.534", "2026%40346.534"]
t.spoken();                                           // => "five thirty-four E M T"
`${t}`;                                               // => "2026@346.53412"
JSON.stringify({ at: t });                            // => "{\"at\":\"2026@346.53412\"}"

t.plus(Duration.WEEK).date();                         // => "2026@353"
t.plusDays(30).date();                                // => "2027@005"
EMT.parse("2026@370").plusYears(1).date();            // => "2027@363"
EMT.parse("2026@346.6").since(EMT.parse("2026@346.5375")).format("md", 1); // => "62.5md"
t < t.plusDays(1);                                    // => true
Duration.parse("62.5md").equals(Duration.parse("0.0625d")); // => true
```

Fractions are truncated, never rounded. Parsing is strict (whole string, ASCII digits, real days
only) and returns the **earliest instant** of the interval the text names:

```js
import { EMT, ms, parseTime, EMTParseError } from "earthmetrictime";

EMT.parse("2026@346.534").equals(EMT.parse("mjd61384.534"));  // => true
EMT.parseUrl("2026%40346.534").stamp(3);              // => "2026@346.534"
parseTime("534.12emt");                               // => 46147968000000n
try { EMT.parse("2025@364"); } catch (e) { e instanceof EMTParseError; } // 2025 is a short year
EMT.parse(new EMT(1796906947968000001n).lossless()).unixNs; // => 1796906947968000001n
ms.parse(ms.stamp(1796906937601, 8));                 // => 1796906937601
```

**`ms`** is the same set of formatters on integer milliseconds (`Date.now()`, `date.getTime()`,
or a `Date`), in plain `number` arithmetic with no `bigint` and no allocation beyond the
string. It agrees with the `bigint` path, and with the specification's test vectors, at
millisecond resolution. Use it in render loops and log hot paths.

```js
import { ms } from "earthmetrictime";

ms.stamp(1796906937600, 3);                           // => "2026@346.534"
ms.time(new Date("2026-12-10T12:48:57.600Z"));        // => "534emt"
ms.fields(1796906937600).weekYear;                    // => 2026
ms.parse("2026@346.534");                             // => 1796906937600
ms.untilNextTick(1796906937600, 3);                   // => 86400
```

`ms.untilNextTick(now, digits)` is the number of milliseconds until a display with that many
digits next changes, so a clock can sleep exactly that long.

No floats: `new EMT(1.5)`, `EMT.fromUnixMs(1.5)` and `Duration.of({ days: 0.5 })` throw.

## Adapters

Every adapter converts through the instant, so time zones and UTC modes never matter. The
date libraries are optional peer dependencies, each loaded only by its own entry point.

| You have | Import | To EMT | From EMT |
|---|---|---|---|
| `Date`, `Date.now()` | `earthmetrictime` | `EMT.fromDate(d)`, `EMT.fromUnixMs(n)`, `ms.stamp(d)` | `t.toDate()`, `t.toUnixMs()` |
| ISO 8601 text | `earthmetrictime` | `EMT.fromIso(s)` (nanosecond-exact) | `t.toIso(digits)` |
| `Temporal.Instant`, `ZonedDateTime` | `earthmetrictime/temporal` | `fromTemporal(x)` | `toInstant(t)`, `toZonedDateTime(t, tz)` |
| Luxon `DateTime` | `earthmetrictime/luxon` | `fromDateTime(dt)` | `toDateTime(t)` |
| date-fns | `earthmetrictime/date-fns` | `formatEMT(date, 3)`, `getEMTWeekYear(date)`, `toEMT(date)` | `parseEMT(text)`, `fromEMT(t)` |
| Day.js | `earthmetrictime/dayjs` (plugin) | `dayjs().emtStamp(3)`, `.emt()`, `.emtWeekYear()` | `dayjs.emt(text)` |
| Moment | `earthmetrictime/moment` (plugin) | `moment().emtStamp(3)`, `.emt()`, `.emtWeekYear()` | `moment.emt(text)` |
| React / Vue / Svelte | `earthmetrictime/react`, `/vue`, `/svelte` | `useEmt()`, `<EmtClock>`, `emtClock()` | see below |

```js
import { EMT } from "earthmetrictime";
import { fromDateTime, toDateTime } from "earthmetrictime/luxon";
import { formatEMT, parseEMT, getEMTWeekYear } from "earthmetrictime/date-fns";
import emtDayjs from "earthmetrictime/dayjs";
import installEMT from "earthmetrictime/moment";
import { DateTime } from "luxon";
import dayjs from "dayjs";
import moment from "moment";

fromDateTime(DateTime.fromISO("2026-12-10T21:48:57.600+09:00")).stamp(3); // => "2026@346.534"
toDateTime(EMT.parse("2026@346.534")).toISO();        // => "2026-12-10T12:48:57.600Z"

formatEMT(new Date("2026-12-10T12:48:57.600Z"), 3);   // => "2026@346.534"
parseEMT("2026@346.534").toISOString();               // => "2026-12-10T12:48:57.600Z"
getEMTWeekYear(new Date(Date.UTC(2027, 0, 1)));       // => 2026

dayjs.extend(emtDayjs);
dayjs("2026-12-10T12:48:57.600Z").emtStamp(3);        // => "2026@346.534"
dayjs.emt("2026@346.534").toISOString();              // => "2026-12-10T12:48:57.600Z"

installEMT(moment);
moment("2026-12-10T12:48:57.600Z").emtStamp(3);       // => "2026@346.534"
moment.emt("2026@346.534").toISOString();             // => "2026-12-10T12:48:57.600Z"
```

Temporal is feature-detected. Where the runtime has no `Temporal` yet, pass a polyfill's
namespace as the last argument (the polyfill is not a dependency of this package):

```js
import { EMT } from "earthmetrictime";
import { fromTemporal, toInstant, toZonedDateTime, hasTemporal } from "earthmetrictime/temporal";
import { Temporal } from "@js-temporal/polyfill";

fromTemporal(Temporal.Instant.from("2026-12-10T12:48:57.6Z")).stamp(3); // => "2026@346.534"
toInstant(EMT.parse("2026@346.534"), Temporal).toString();              // => "2026-12-10T12:48:57.6Z"
toZonedDateTime(EMT.parse("2026@346.534"), "Asia/Tokyo", Temporal).hour; // => 21
typeof hasTemporal();                                 // => "boolean"
```

## `<emt-clock>`

A framework-free custom element in its own entry point (`earthmetrictime/clock-element`, also
included in `emt.min.js`). Importing it registers the tag.

```html
<script type="module">import "earthmetrictime/clock-element";</script>

<emt-clock></emt-clock>                                 <!-- 2026@346.534 -->
<emt-clock form="time" precision="5"></emt-clock>       <!-- 534.12emt -->
<emt-clock form="clock"></emt-clock>                    <!-- .534 -->
<emt-clock at="2026@346.534" precision="5"></emt-clock> <!-- a fixed instant, not ticking -->
```

| Attribute | Values | Default |
|---|---|---|
| `form` | `stamp`, `date`, `time`, `clock`, `short`, `mjd`, `restricted` | `stamp` |
| `precision` | digits after the point, 0–18 (for `time`: total digits, at least 3) | `3` |
| `at` | a stamp or ISO 8601 instant to show instead of now | none |

It renders plain text into itself (style it like any inline element; `font-variant-numeric:
tabular-nums` stops it jiggling), wakes exactly when its text next changes (every 86.4 s at the
default precision), and schedules nothing while the page is hidden or the element is detached.
Its accessible name (`aria-label`) is the spoken form, "five thirty-four E M T" (with the day
in front where the form shows one), and changes once per milliday. For server rendering,
`renderClock(Date.now(), "stamp", 3)` and `clockLabel(Date.now(), "stamp")` give the same text.

## React, Vue, Svelte

Separate entry points; `react` and `vue` are optional peer dependencies, and the Svelte store
imports nothing from Svelte. All three re-render only when the text changes (every 86.4 s at
the default precision), stop while the tab is hidden, and expose the spoken form as a label.

```jsx
import { useEmt, EmtClock } from "earthmetrictime/react";

function Header() {
  const { text, label } = useEmt({ form: "time" });      // "534emt"; null until hydrated
  return <span aria-label={label ?? undefined}>{text ?? "…"}</span>;
}

<EmtClock />                                   // <time role="timer">2026@346.534</time>
<EmtClock form="time" precision={5} className="clock" />
<EmtClock at={order.createdAt} />              // a fixed instant; rendered on the server too
```

```vue
<script setup>
import { useEmt } from "earthmetrictime/vue";
const { text, label } = useEmt({ form: "time" });        // refs; options may be refs or getters
</script>
<template><time role="timer" :aria-label="label">{{ text ?? "…" }}</time></template>
```

```svelte
<script>
  import { emtClock } from "earthmetrictime/svelte";
  const clock = emtClock({ form: "time" });
</script>
<time role="timer" aria-label={$clock?.label}>{$clock?.text ?? "…"}</time>
```

**Server rendering and hydration.** A server cannot know what time it will be in the browser, so
a live clock renders a placeholder on the server and the *same* placeholder on the client's
first, hydrating render; the live text appears only after hydration. In React this is
`useSyncExternalStore` with a server snapshot; in Vue the refs are filled in `onMounted`. There
is no hydration mismatch and no `suppressHydrationWarning`. `<EmtClock>`'s default placeholder is
made of figure spaces of the clock's final width, so nothing shifts when the time arrives. A clock
given a fixed `at` is deterministic and renders its text on the server. (The Svelte store's
value is `null` on the server.)

## An `Intl.DateTimeFormat`-shaped formatter

For code that already passes a formatter object around:

```js
import { EMTFormat } from "earthmetrictime";

const fmt = new EMTFormat("en-GB", { form: "stamp", precision: 3 });   // the locale is accepted and ignored
const d = new Date("2026-12-10T12:48:57.600Z");
fmt.format(d);                                        // => "2026@346.534"
[d, d].map(fmt.format);                               // => ["2026@346.534", "2026@346.534"]
fmt.formatToParts(d).map((p) => p.type);              // => ["weekYear", "literal", "day", "literal", "fraction"]
fmt.formatRange(d, new Date(d.getTime() + 86400000)); // => "2026@346.534 – 2026@347.534"
fmt.resolvedOptions().timeZone;                       // => "UTC"
new EMTFormat({ form: "time", precision: 5 }).format(d);   // => "534.00emt"
new EMTFormat({ form: "spoken" }).format(d);          // => "five thirty-four E M T"
```

Forms: `stamp`, `date`, `time`, `clock`, `short`, `mjd`, `restricted`, `url`, `spoken`. It
takes a `Date`, integer milliseconds, an `EMT`, or nothing (now).

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host`, and the browser's own `<input type="email">`
accepts it (`validator.js` and `zod` reject it). Check first, and use the URL-safe or restricted spellings where they apply:

```js
import { EMT, isStamp } from "earthmetrictime";

[isStamp("2026@346.534"), isStamp("someone@example.org")]; // => [true, false]
EMT.parse("2026@346.534").url(3);                     // => "2026%40346.534"
EMT.parse("2026@346.534").restricted(3);              // => "2026emt346.534"
new URL("http://2026@046.534/").hostname;             // => "38.0.2.22"
```

That last line is why a stamp never goes directly after `//`. In HTML, wrap stamps in `<time>`
or `<code>` so nothing auto-links them, and keep machine logs on ISO 8601 with the stamp as an
extra field (`{ time: t.toIso(3), emt: t.stamp() }`): e-mail scrubbers delete bare stamps.

## Command line

```
$ npx earthmetrictime
2026@346.53412
$ npx earthmetrictime now --form all -p 3
$ npx earthmetrictime convert 2026@346.534 2026-12-10T12:48:57.6Z unix:1796906937
2026-12-10T12:48:57.6Z
2026@346.53400
2026@346.53399
$ npx earthmetrictime explain 2026@346.534
2026@346.534
  week-year   2026  (371 days: long, has a leap week)
  day         346  (days count from 0; last day is 370)
  weekday     Thursday  (ISO weekday 4; the 0-based field weekday is 3)
  week        week 50  (the ISO week; the 0-based field week is 49)
  quarter     Q4, week 11 of the quarter  (the 0-based field quarter is 3)
  in words    the 11th Thursday of Q4 2026  ·  Thursday of week 50, 2026
  ...
$ npx earthmetrictime 2026@346.534      # a bare value is converted
2026-12-10T12:48:57.6Z
$ npx earthmetrictime now --form display
Thursday · week 50 · Q4
```

The tool reads the clock and never sets it.

## Functional API

Everything is also exported as functions on `bigint` nanoseconds, mirroring the reference
implementation: `fromUnixNs`, `toUnixNs`, `yearStart`, `yearLength`, `isLongYear`, `plusYears`,
`formatStamp`, `formatDate`, `formatRestricted`, `formatUrl`, `formatShort`, `formatTime`,
`formatClock`, `formatMjd`, `formatDuration`, `parse`, `parseUrl`, `parseTime`,
`parseDuration`, `parseTicks` (parse at another resolution), `spoken`, `labels`, `words`,
`parseWords`, `ordinal`, `nthWeekdayOfQuarter`, `nthWeekdayOfYear`, `nextQuarterly`,
`durationWords`, `parseDurationWords`, the unit constants, plus
`formatIso` / `parseIso`, `isStamp`, and the floor-division helpers `floorDiv` / `floorMod`.

## Limits worth knowing

- `EMT.now()` has the resolution of `Date.now()` (milliseconds). With Temporal,
  `now()` from `earthmetrictime/temporal` uses the runtime's full clock resolution.
- `Date` covers about ±273 000 years at millisecond resolution; `EMT` is nanosecond-exact for
  week-years of up to ten digits (about ±10 billion years). `toDate()` floors to the millisecond and throws outside Date's range.
- A stamp names an interval, and parsing gives the earliest instant inside it. Fewer than 14
  digits is a *reading*, not a lossless encoding; 14 or more digits carry a nanosecond exactly
  (`EMT.parse(t.stamp(14))` equals `t`), and 8 or more carry a `Date` exactly on the `ms` path.
  `t.lossless()` is the shortest exact stamp, and it is what `JSON.stringify(t)` writes.
- Leap seconds are not representable (`23:59:60` is rejected), as in POSIX time.
- Requires `bigint` (every browser since 2020, Node 10.4+); the builds target ES2022.

## Develop

```
npm ci && npm run build && npm test     # Node
bun test                                # the same suite under Bun
```

The suite loads the repository's `vectors/vectors.json` in full. See `STATUS.md` for exactly
what has been run.

## Licence

Dual-licensed under the MIT licence or the Apache License 2.0, at your option. The texts are in
`LICENSE-MIT` and `LICENSE-APACHE`, which ship in the package.
