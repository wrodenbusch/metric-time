# Earth Metric Time: browser extension

A toolbar button that shows the time as plain decimal numbers that read the same everywhere on
Earth, for example `2026@346.534`: week-year 2026, day 346, 53.4 % of the UTC day elapsed.
Manifest V3, Chrome and Firefox from one source tree. Not published to any store.

## What it does

- **Popup**: the live clock on a Sun-hand dial, the stamp, the weekday, the week (1–53) and the
  quarter (Q1–Q4, with the week of the quarter), the date in words ("the 11th Thursday of Q4
  2026"), and a converter with three linked fields: an EMT stamp, ISO 8601 UTC, and your
  local date and time. Type in any one and the other two follow.
- **Clock page**: a full-page dial, opened from the popup. In the `-newtab` builds it is also
  the new-tab page.
- **Stamps on web pages (off by default)**: adds the stamp to the *tooltip* of
  `<time datetime="...">` elements, and only those whose `datetime` is a complete instant (a
  date, a time and `Z` or a UTC offset). It never reads page text, never changes what a page
  shows, and guesses at nothing. Use it once on the current page ("Annotate this page"), or
  switch on "Always", which asks the browser for permission to read pages.

## Privacy and permissions

| Permission | Why | When |
|---|---|---|
| `activeTab` | "Annotate this page" runs on the tab you are looking at | only when you press the button |
| `scripting` | to inject the annotation script | only after you ask |
| access to all sites (`<all_urls>`) | "Always annotate" | **optional**: requested when you tick the box, removed when you untick it |

There is no background script, no content script registered at install, no `storage`, no
network request, no analytics, and no remote code: every file the extension runs is in the
package. The one preference (3 or 5 digits) is kept in the popup's own `localStorage`. The
tests assert all of this against the built files.

## Build

```
cd libs/js && npm ci && npm run build          # the library bundle the extension uses
cd apps/browser-extension && npm ci && npm run build
```

One command, four unpacked extensions:

| Directory | For |
|---|---|
| `dist/chrome` | Chrome, Edge and other Chromium browsers (121+) |
| `dist/firefox` | Firefox 128+ |
| `dist/chrome-newtab`, `dist/firefox-newtab` | the same, plus the clock as the new-tab page |

A new-tab override is a fixed line in the manifest and cannot be switched on later, so
"optional" means a second build rather than a setting.

Load it: Chrome → `chrome://extensions` → Developer mode → *Load unpacked* → `dist/chrome`.
Firefox → `about:debugging#/runtime/this-firefox` → *Load Temporary Add-on* → `dist/firefox/manifest.json`.

## How it is put together

- `src/manifest.json` is the single manifest; the build removes the Firefox-only key for
  Chrome and adds the new-tab override for the `-newtab` variants.
- The popup and clock page use the library's browser bundle, `libs/js/dist/emt.min.js`, copied
  in unchanged (a test compares the bytes).
- `src/content.ts` is bundled from the library's TypeScript sources (`libs/js/src`), so the
  page script is 5 kB rather than the whole library, and uses the same tested arithmetic.
- Icons are drawn by the build script from the website's mark; there are no binary sources.
- Palette and type are the website's: Fraunces and IBM Plex Mono (both SIL Open Font License;
  the licence texts ship beside the fonts).

## Test

```
npm test          # static checks + the extension loaded into headless Chromium
npm run lint      # web-ext lint on both Firefox builds
```

See `STATUS.md` for exactly what has and has not been run.
