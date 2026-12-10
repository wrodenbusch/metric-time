# Pre-release review: `libs/js` (`earthmetrictime` 0.1.0)

**Verdict: READY AFTER FIXES.** The code is correct and well tested. Two packaging and licensing defects must be fixed before `npm publish`.

Reviewer: independent, read-only. Reviewed 2026-12-10 against SPEC 1.0 draft 5, `reference/emt_ref.py` and `vectors/vectors.json`.

## What was verified

- **Tests.** Built and tested in a temp copy (`/tmp/jsrev.uZzt`) after `npm ci --ignore-scripts`: **66 passed, 0 failed, 0 skipped** on Node 22.21.1. That includes real headless Chromium. `test/helpers.mjs:10` reads the repository's `vectors/vectors.json` in full and asserts 6 576 instants. Every vector category the spec requires is exercised: instants, parse_ok/bad, parse_url_ok, time_ok/bad, years, plus_years, durations, roundtrip, duration_ok/bad, duration_roundtrip and spoken.
- **Differential fuzz against the reference (my own run, not part of the suite).** 20 000 random cases with **0 mismatches**. The cases covered:
  - stamps and restricted forms (negative, `-0000`, 5 to 10 digit years, 1 to 18 fraction digits);
  - `mjd` / `MJD ` / `MJD` day counts, including negative ones;
  - times alone, with `emt` and ` EMT`;
  - durations in all four units, including 19 fraction digits and leading zeros;
  - `formatStamp`, `formatMjd`, `formatTime` and `formatDuration` on random instants within ±10^21 ns at random precision.
- **Spec rules.** All four rules hold:
  - Floor division: `core.ts:65-78` handles bigint and number.
  - Truncation, never rounding: `fracDigits`, and `ms.ts:60-67`, which is exact below 2^53 and switches to bigint above 8 digits.
  - Earliest-instant parse: `core.ts:311-314` matches `_earliest`.
  - The regexes are character-for-character those of the reference. JS `$` without the `m` flag is equivalent to Python's `\Z`.
- **Naming.** No public field or accessor is called bare `year`. The test suite asserts this and the type tests use `@ts-expect-error` on `.year`. `EMTFormat` part types use `weekYear`, not Intl's `year`.
- **No floats.** Instants are `bigint` ns, or integer ms on the `ms` path. Non-integers are refused.
- **Range.** Week-years are limited to 10 digits (the reference is unbounded). This is documented, the library throws cleanly beyond the limit, and every vector is inside it.
- **SPEC §4 guards.** `test/not-an-email.test.mjs` asserts the following for the three stamps the spec names:
  - validator.js and zod reject them;
  - the WHATWG pattern accepts them (asserted as the documented hazard);
  - `isStamp` acts as the guard;
  - `new URL("http://2026@046.534/")` gives host `38.0.2.22`.

  The clock element and the bindings write only `textContent`. There is no `innerHTML`, `eval`, `v-html` or `{@html}`.
- **Registry name.** `earthmetrictime`, `emt-js`, `earth-metric-time`, `earth_metric_time` and `earthmetric-time` all return 404 on registry.npmjs.org. The name looks free and nothing similar exists.

## Blockers

1. **The licence files are not in the published tarball.** `package.json:132-136` sets `"files": ["dist", "README.md", "STATUS.md"]`. npm does not add `LICENSE-MIT` / `LICENSE-APACHE` on its own; it only auto-includes files named `LICENSE`/`LICENCE`. `npm pack --dry-run` lists 74 files, and none of them is a licence. The MIT terms require the notice to accompany copies.
   **Fix:** add `"LICENSE-MIT", "LICENSE-APACHE"` to `files`, then confirm with `npm pack --dry-run | grep -i licen`.

2. **The shipped STATUS.md contradicts the licence.** `STATUS.md:123-124` says "Licence: the owner has not chosen one. `package.json` says `"license": "UNLICENSED"`; there is no LICENSE file." STATUS.md is in `files`, so this text would ship inside the package, next to `"license": "MIT OR Apache-2.0"`.
   **Fix:** replace it with "Dual-licensed MIT OR Apache-2.0; see LICENSE-MIT and LICENSE-APACHE."

## Should-fix

3. **`package.json` has no `repository` or `bugs` field.** The npm page will have no source link. `npm publish --provenance` also requires `repository.url` to match the building repository.
   **Fix:**
   `"repository": {"type": "git", "url": "git+https://github.com/wrodenbusch/metric-time.git", "directory": "libs/js"}`, plus a `bugs` URL.

4. **The minified bundle carries no licence notice.** `scripts/build.mjs:47` sets the banner to `/*! earthmetrictime 0.1.0 | https://earthmetrictime.com */`. README:20 tells users to copy `dist/emt.min.js` next to their page on its own.
   **Fix:** append ` | MIT OR Apache-2.0` to the banner.
   The version is also hard-coded in three places: the banner, `src/index.ts:32` (`VERSION = "0.1.0"`) and `package.json`. Read it from `package.json` in `build.mjs` and inject it with esbuild `define`, so 0.1.1 cannot ship with mismatched versions.

5. **README has no licence section.** It also still says "(Not yet published to npm; until then `npm install ./libs/js` ...)" at README:17.
   **Fix:** add a `## Licence` section (MIT OR Apache-2.0, at your option) and delete line 17 in the publishing commit.

6. **The `"browser"` field points at ESM.** `package.json:20` is `"browser": "./dist/esm/index.js"`. Bundlers that honour `browser` over `main` for `require()` (browserify, webpack 4) would load ESM syntax from CommonJS and fail. The `exports` map already covers modern tools.
   **Fix:** remove the `browser` field, or point it at `./dist/cjs/index.js`.

7. **`peerDependencies` claim versions that were never run.** `package.json:152-159` declares `react >=18`, `luxon >=2`, `date-fns >=2` and `dayjs >=1.8`. Per `STATUS.md:73, 112-113`, only react 19, luxon 3, date-fns 4, dayjs 1.11 and moment 2.30 were tested.
   **Fix:** either narrow the ranges to the tested majors (`react ^19`, `luxon ^3`, `date-fns ^4`, …), or run the suite once against the oldest declared versions.

## Nits

8. **STATUS.md is out of date in two places.** `STATUS.md:9` says the bundle is 21 793 bytes; a fresh build is 21 810 bytes, and that build is byte-identical to the committed `dist/emt.min.js`. Also, the checked-out `node_modules` is stale: it lacks react, vue and svelte, so `npm run build` in the tree fails with TS2307 until `npm ci` is run. STATUS already says to run `npm ci` first.

9. **CLI usability (`src/cli.ts`).**
   - `earthmetrictime 2026@346.534` with no subcommand prints usage and exits 2, instead of treating the argument as `convert`.
   - There is no `--version`.
   - `convert 2025@364` (a well-formed stamp whose day does not exist) reports "expected an EMT stamp (2026@346.534) …". It should pass through the parser's "day 364 out of range for week-year 2025".

10. **The public API exports internals.** `src/index.ts` exports `floorDiv`, `floorMod`, `earliest` and `parseTicks`, which commits them to semver from 0.1. Consider moving them to an `/internal` entry or leaving them unexported.

11. **`Duration` is inconsistent with `EMT`.**
    - `Duration.toJSON()` (`src/emt.ts:76`) returns a nanosecond string, while `EMT.toJSON()` returns a stamp. Pick one convention and document it, e.g. a 14-digit `d` duration.
    - `Duration.toMilliseconds()` (`src/emt.ts:86`) silently loses precision beyond 2^53 ms, whereas `EMT.toUnixMs()` throws.
    - `EMT.since` and `EMT.until` (`src/emt.ts:417-424`) do not brand-check their argument, unlike `plus` and `minus`.

12. **`<time>` without `datetime`.** The React and Vue bindings render `<time>` with no `datetime` attribute. Adding the ISO instant (`datetime="2026-12-10T12:48:57Z"`) gives machines a parseable value; this is in the spirit of §4.3.

13. **A doc example cannot work in a browser.** `src/clock-element.ts:4` (and so the shipped `.d.ts` JSDoc) shows `<script type="module" src="earthmetrictime/clock-element">`. A bare specifier fails in a browser without an import map. Show `import "earthmetrictime/clock-element";` for bundler users instead.

14. **The `"./browser"` export has no types.** `package.json:125` maps it to the IIFE. It has no `types` condition, and importing it from ESM gives an empty module, since the IIFE assigns a global. Either document it as a `<script>`-only path or drop it from `exports` (`unpkg`/`jsdelivr` already point at it).

15. **`engines.node >=18`.** Node 18 and 20 are past end-of-life. STATUS does show the artefacts passing on both, so the setting is defensible, but `>=20` would be more honest to support.

## Security / supply chain

- There are no runtime `dependencies` and no `install`/`postinstall` scripts in the published package. `prepack` runs the build, so publish from a clean `npm ci` checkout.
- `npm ci` on the dev tree reports 0 vulnerabilities. esbuild, a dev dependency, has a postinstall script; it does not affect consumers.
- Recommended for publishing:
  - enable npm 2FA;
  - publish with `--provenance` from CI (this needs finding 3);
  - check the tarball with `npm pack --dry-run` before every release.
