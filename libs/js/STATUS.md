# Status: libs/js (`earthmetrictime` 0.1.0)

Implements specification 1.0 draft 7: 1-based week and quarter labels, dates in words and their
strict reading, quarterly recurrences, four-week moons, the deciday and centiday units with
constants for all five units, and durations in words ("2 centi", "2 centidays"). Passes every
section of `vectors/vectors.json`: 85 tests, 0 failures on Node 22 and on Bun 1.3, run on Linux
x86-64 on 2026-12-11. Not yet published to npm; `npm pack --dry-run` produces a 77-file, 67.7 kB
tarball that includes both licence texts.

## What was built

`npm run build` (esbuild 0.25 + TypeScript 5): `dist/esm` and `dist/cjs` (one file per module,
with `.d.ts` beside each), and `dist/emt.min.js` (28 687 bytes, IIFE, global `EMT`; banner carries the version and the licence). `tsc`
type-checks the sources in strict mode with `noUncheckedIndexedAccess` as part of the build.
`dist/` is git-ignored by the repository; **`dist/emt.min.js` alone is force-added** so a static
site can include it without a build step. Rebuild it with `npm ci && npm run build`.

## What was run, and what passed

| Environment | Result |
|---|---|
| Node 22.21.1, `npm test` (node:test, 13 files) | **85 passed, 0 failed, 0 skipped** |
| Bun 1.3.11, `bun test` (the same files) | **85 passed, 0 failed** |
| Node 18.20.8 and Node 20.20.2 (`node:18-slim`, `node:20-slim`), running the artefacts built on Node 22 | draft 7 build: **84 passed, 0 failed**, 1 skipped (no Chromium in the container) on each |
| `npm pack --dry-run` | 77 files, 67.7 kB; `LICENSE-MIT`, `LICENSE-APACHE`, `README.md`, `STATUS.md`, `CHANGELOG.md` included; no sources or tests (asserted by `test/packaging.test.mjs`) |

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
  `roundtrip` 407, `duration_ok` 27 (including `1dd`, `2cd`), `duration_bad` 26 (all rejected), `duration_roundtrip` 200,
  `spoken` 1 000 (functions, `EMT.spoken()` and the millisecond path).
- Draft 6 (§3a), `test/words.test.mjs`: `words` 377 rows (all six labels through `labels()`,
  the `EMT` getters and `EMT.labels`; all six styles through `words()` and `EMT.words()`; every
  non-display style read back by `parseWords()` and `EMT.fromWords()`, and every Fall row again
  with "Autumn"), `words_bad` 17 (all rejected with `EMTParseError`), `recur_quarter` 60,
  `recur_year` 25, `next_quarterly` 60 (function and `EMT.nextQuarterly()`).
- Draft 7 (§3b and moons), `test/draft7.test.mjs`: `units` 5 (the constants, `DURATION_UNITS`
  and the `Duration` statics), `duration_units` 52 rows × 6 forms (formatted in `dd` and `cd`
  and read back), `duration_words` 50 rows × 14 forms (function and `Duration#words`, each read
  back by `parseDurationWords`), `duration_words_ok` 19, `duration_words_bad` 24 (all rejected),
  `moons` 377 (labels, `EMT` getters, the `moon` style, read back by `parseWords`), `moons_bad` 14
  (all rejected).
- Adapters: Temporal (through `@js-temporal/polyfill`, passed explicitly; neither Node 22 nor
  Bun 1.3 has a native `Temporal`) holds all 6 576 rows exactly to the nanosecond. Luxon,
  Day.js and Moment: all 6 576 rows at millisecond resolution, cross-checked against each
  library's own ISO week-year / week / weekday. date-fns: 5 000+ rows from year 100 on,
  cross-checked against `getISOWeekYear` / `getISOWeek` / `getISODay`. The adapter tests run with
  `TZ=America/St_Johns` to show the local zone has no effect.

## Framework bindings (`earthmetrictime/react`, `/vue`, `/svelte`) and `EMTFormat`

Run with react 19.3.1 + react-dom, vue 3.5.47, svelte 5.60.2 (dev dependencies only).

- **React**: `renderToString` on the server (no DOM present) gives placeholders for live clocks
  and real text for a fixed `at`; `hydrateRoot` on that exact markup in jsdom logs **no warnings
  and keeps the server's DOM node**; then ticking, pausing while hidden, no re-render while the
  text is unchanged, unmount. A negative control (a component that renders the time directly)
  does make React report a mismatch, so the test can tell the difference.
- **Vue**: the same sequence with `vue/server-renderer` and `createSSRApp().mount()`, with the
  same negative control, plus reactive options and use outside a component.
- **Svelte**: the store against `svelte/store` (`get`, `derived`), and a component compiled by
  `svelte/compiler` and rendered by `svelte/server` and by the client runtime (`mount`, in a
  child process with the `browser` export condition and jsdom). Svelte's own hydration of
  server markup was **not** run.
- **`EMTFormat`**: all 6 576 instants × 8 forms and the 1 000 spoken vectors; `formatToParts`
  rejoins to the text for every one.
- The type-consumer compile covers the three bindings and `EMTFormat` (ESM and CommonJS).

Not run: Next.js, Remix, Nuxt, SvelteKit or any other meta-framework; React 18 (only 19);
React Native; Vue 2; Svelte 3 and 4 (the store uses only the store contract, but only 5 was run);
real browsers for the bindings (jsdom only; the plain `<emt-clock>` element is the part that ran
in Chromium).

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
- Older majors of the date libraries and frameworks: `peerDependencies` declares only the
  majors that were run (react 19, vue 3.5+, luxon 3, date-fns 4, dayjs 1.11+, moment 2.30+);
  a test asserts each declared major equals the installed one.
- The draft 6 and 7 functions through the minified bundle: they are exported on the global (`EMT.words`,
  `EMT.parseWords` ...) and the browser extension's tests use them in Chromium, but this
  package's jsdom bundle test checks only the draft 5 surface.
- The CLI never sets the clock; there is no clock-setting code in this package.

## Notes

- The clock element schedules with timers only. An earlier version used `requestAnimationFrame`
  for fast precisions and stalled in headless Chromium, where frames are not produced although
  `document.hidden` is false; the Chromium test caught it about one run in ten.
- Screen readers were not used: the `aria-label` text is asserted, how assistive technology
  announces it is **untested**.
- Licence: dual-licensed MIT OR Apache-2.0; see `LICENSE-MIT` and `LICENSE-APACHE` (both in
  the published package).
- Labels: `quarterNumber` and `weekOfQuarter` are `null` (not `undefined`) in the leap week, as
  in the vectors. The 0-based `week`, `weekday` and `quarter` fields are unchanged.
- Range: calendar numbers are JavaScript numbers, so week-years are limited to ten digits
  (about ±10 billion years); the reference implementation is unbounded. Outside that range the
  library throws rather than losing exactness.
- Stricter than the reference in one respect: formatters throw for a precision outside 0–18.
- `EMT.now()` has `Date.now()`'s millisecond resolution.
