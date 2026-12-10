# Status: libs/js (`earthmetrictime` 0.1.0)

Everything below was run on the build machine (Linux x86-64) on 2026-12-10 against specification
draft 5. Nothing here is published; nothing was uploaded to npm.

## What was built

`npm run build` (esbuild 0.25 + TypeScript 5): `dist/esm` and `dist/cjs` (one file per module,
with `.d.ts` beside each), and `dist/emt.min.js` (19 290 bytes, IIFE, global `EMT`). `tsc`
type-checks the sources in strict mode with `noUncheckedIndexedAccess` as part of the build.
`dist/` is git-ignored by the repository; **`dist/emt.min.js` alone is force-added** so a static
site can include it without a build step. Rebuild it with `npm ci && npm run build`.

## What was run, and what passed

| Environment | Result |
|---|---|
| Node 22.21.1, `npm test` (node:test, 9 files) | **60 passed, 0 failed, 0 skipped** (the whole suite was also run 25 times in a row: 0 failures) |
| Bun 1.3.11, `bun test` (the same files) | **60 passed, 0 failed** |
| Node 18.20.8 and Node 20.20.2 (`node:18-slim`, `node:20-slim`), running the artefacts built on Node 22 | **59 passed**, 1 skipped (no Chromium in the container) on each |

How the browser bundle was checked (both run as part of `npm test`):

1. **jsdom 26**: `dist/emt.min.js` is loaded through a classic `<script>` element; the global,
   the full instant vectors through the minified code, element upgrade, every `form`, attribute
   changes, the spoken `aria-label`, ticking, pausing on `visibilitychange` with
   `document.hidden`, and stopping on removal.
2. **Real headless Chromium** (Playwright's `chrome-headless-shell` build found in the user
   cache; not a dependency): a file:// page loads the bundle, calls the API, and confirms that
   `<emt-clock>` renders and ticks. The test skips itself, visibly, when no binary is found.

Firefox, Safari, and any mobile browser: **never run**.

## Vectors (`vectors/vectors.json`, read in full from the repository, never copied)

- `instants`: all 6 576 rows, all 9 fields and all 14 written forms, through the `bigint`
  functions and the `EMT` class; again through the CommonJS build; again through the minified
  browser bundle in jsdom.
- The fast millisecond path (`ms.*`, plain numbers): all 6 576 rows are inside `Date`'s range.
  Calendar fields and date-level forms are compared with the vectors directly for every row;
  fractional forms are compared with the vectors directly for the 2 767 rows that are whole
  milliseconds, and with the `bigint` core on the floored instant for the other 3 809.
- `parse_ok` 29, `parse_bad` 41 (all rejected), `parse_url_ok` 3, `time_ok` 9, `time_bad` 17
  (all rejected), `years` 863, `plus_years` 9 (clamp and raise), `durations` 9,
  `roundtrip` 407, `duration_ok` 17, `duration_bad` 20 (all rejected), `duration_roundtrip` 200,
  `spoken` 1 000 (functions, `EMT.spoken()` and the millisecond path).
- Adapters: Temporal (through `@js-temporal/polyfill`, passed explicitly; neither Node 22 nor
  Bun 1.3 has a native `Temporal`) holds all 6 576 rows exactly to the nanosecond. Luxon,
  Day.js and Moment: all 6 576 rows at millisecond resolution, cross-checked against each
  library's own ISO week-year / week / weekday. date-fns: 5 000+ rows from year 100 on,
  cross-checked against `getISOWeekYear` / `getISOWeek` / `getISODay`. The adapter tests run with
  `TZ=America/St_Johns` to show the local zone has no effect.

## Beyond the vectors

- Seeded property tests: 20 000 instants against `Date.toISOString` and an independently
  written ISO-week computation; 6 000 instants × rotating precision for millisecond path =
  `bigint` path on every form; 3 000 arbitrary `bigint` instants × 19 precisions for the parse
  laws (`parse(format(t,p)) ≤ t`, `format(parse(s),p) = s`, exact from 14 digits); 5 000 `Date`
  values for the same rule at millisecond resolution (exact from 8 digits); `untilNextTick`
  lands exactly on the next change of the text.
- Every `js` block in `README.md` is executed and every `// =>` value in it is checked (42+ lines).
- Type declarations: a strict consumer is compiled against the package's `exports` map with
  `skipLibCheck` off, once as ESM and once as CommonJS (Node16 resolution), including
  `@ts-expect-error` lines proving that `.year`, number instants and unknown units do not compile.
- Values from the ESM copy and the CommonJS copy interoperate (`equals`, `plus`): the classes
  use brands, not `instanceof`.
- SPEC §4 ("not an e-mail"): `validator.js` 13.15 (`isEmail`, `isURL`, `isFQDN`, `isIP`) and
  zod 4.6 (`email()`, `url()`) **reject** a stamp (asserted). The WHATWG e-mail pattern and
  jsdom's `<input type="email">` **accept** it (also asserted, as the documented hazard);
  `isStamp()` is the guard. `new URL("http://2026@046.534/")` gives host `38.0.2.22`, as the
  specification says.

## Performance (one run on this machine, Node 22; indicative only)

`ms.stamp(t, 3)` about 65 ns, `ms.time(t)` about 50 ns, `EMT.fromUnixMs(t).stamp(3)` about
650 ns, against about 800 ns for `new Date(t).toISOString()`.

## Never executed / not done

- Deno: not run. Node below 18: not run (the package declares `engines.node >= 18`).
- A native `Temporal` (no runtime here has one): only the feature-detection branch that reports
  its absence was exercised; the conversions ran against the polyfill.
- `npx earthmetrictime` from the registry: not possible before publication. The bin script
  itself (`dist/cjs/cli.js`) is run by the tests under Node.
- Bundlers (webpack, Vite, Rollup) and tree-shaking were not tested; `sideEffects` is declared
  for the clock element and the browser bundle.
- luxon 2.x, date-fns 2.x/3.x, and old Day.js/Moment releases named in `peerDependencies`:
  only luxon 3, date-fns 4, dayjs 1.11 and moment 2.30 were run.
- The CLI never sets the clock; there is no clock-setting code in this package.

## Notes

- The clock element schedules with timers only. An earlier version used `requestAnimationFrame`
  for fast precisions and stalled in headless Chromium, where frames are not produced although
  `document.hidden` is false; the Chromium test caught it about one run in ten.
- Screen readers were not used: the `aria-label` text is asserted, how assistive technology
  announces it is **untested**.
- Licence: the owner has not chosen one. `package.json` says `"license": "UNLICENSED"`; there
  is no LICENSE file.
- Range: calendar numbers are JavaScript numbers, so week-years are limited to ten digits
  (about ±10 billion years); the reference implementation is unbounded. Outside that range the
  library throws rather than losing exactness.
- Stricter than the reference in one respect: formatters throw for a precision outside 0–18.
- `EMT.now()` has `Date.now()`'s millisecond resolution.
