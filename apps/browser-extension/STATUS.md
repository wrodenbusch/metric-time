# Status: apps/browser-extension (Earth Metric Time 0.1.0, Manifest V3)

Everything below was run on the build machine (Linux x86-64, Node 22.21.1) on 2026-12-10,
last against the draft 6 library build (1-based week and quarter labels, dates in words).
**Nothing was published to any store, and no store account was touched.**

## What was built

`npm run build` (one command) produces `dist/chrome`, `dist/firefox`, `dist/chrome-newtab` and
`dist/firefox-newtab` (about 200 kB each, most of it the two fonts). `dist/` is git-ignored; it
is rebuilt from source. The build needs `libs/js/dist/emt.min.js`, which is committed.

## What was run, and what passed

`npm test`: **9 passed, 0 failed, 0 skipped** (draft 6 build; the draft 5 build passed five
runs in a row). Driven by playwright-core
1.65 against Chrome for Testing 151.0.7922.34 (a Playwright Chromium build already present in
the user cache), in the new headless mode, with the unpacked extension loaded through
`--load-extension`.

Static checks on all four builds:
- manifest: MV3; permissions exactly `activeTab` and `scripting`; `<all_urls>` only under
  `optional_host_permissions`; no `host_permissions`, `content_scripts`, `background`,
  `web_accessible_resources` or CSP override; the new-tab override only in the `-newtab` builds.
- every shipped text file: no URL other than the project's own link and the SVG namespace; no
  `fetch`, `XMLHttpRequest`, `WebSocket`, `sendBeacon`, `eval`, `new Function`, `chrome.storage`,
  `chrome.cookies`, `chrome.webRequest` or `chrome.history`; no inline script or inline handler.
- the bundled `emt.min.js` is byte-identical to the library's build.

In Chromium, with the real extension loaded:
- **popup**: renders with no console errors; stamp, weekday, week and quarter (shown 1-based:
  "Thu · 4", "50 of 53", "Q4 · wk 11", or "leap week"), the date in words ("the 11th Thursday of
  Q4 2026") and the dial hand's angle agree with the library evaluated at the same moment; the bundled font loads; the display
  ticks; the digits preference persists.
- **converter**: its note line is asserted exactly ("Thursday · week 50 · Q4 · the 11th Thursday
  of Q4 2026 · five thirty-four E M T", and "Friday · leap week · leap Friday 2026 ..." for
  1 January 2027); stamp → UTC and local, UTC (with and without an offset) → stamp, local → stamp,
  day counts and the `%40` spelling; `2025@364`, an e-mail address and other nonsense are refused.
- **clock page**: renders, with the display line ("Thursday · week 50 · Q4") and the date in
  words matching the library; is *not* the new-tab page in the normal build and *is* in the
  `-newtab` build (`chrome://newtab/` checked in both).
- **off by default**: on a fixture page nothing is annotated; the extension holds no host
  permission and no registered content script; and when the test asks the browser to inject the
  script anyway, the browser refuses.
- **annotation, enabled**: the three `<time>` elements that are instants get the stamp in their
  tooltip (an existing tooltip is kept, `2027-01-01` reads `2026@368.000`); a bare date, a local
  time without zone, a duration, a week, a leap second and a `<time>` without `datetime` are
  left alone; visible text and prose are unchanged; nothing leaks into the page's own globals;
  elements added later and changed `datetime` attributes are followed; running it twice is
  harmless; switching it off unregisters it.

`npm run lint`: `web-ext lint` 8.10 on `dist/firefox` and `dist/firefox-newtab`: **0 errors,
0 warnings, 0 notices**.

## Exactly how the opt-in path was tested, and what that leaves out

The browser's permission prompt cannot be clicked from a test. So the annotation test loads a
copy of the Chrome build whose manifest already grants `http://127.0.0.1/*`, and replaces
`chrome.permissions.request` with a function that answers "yes" before clicking the real
"Always" switch. Everything after the prompt is the real thing: the popup's own code registers
the script through `chrome.scripting`, and the browser injects it into the fixture page.

**Never executed:**
- The real permission prompt, with a person accepting or declining it.
- "Annotate this page" through the toolbar button. `activeTab` is granted only by a real click
  on the toolbar icon; the test runs the same script through `chrome.scripting.executeScript`
  with the granted origin instead.
- **Firefox beyond installation.** One manual run of
  `MOZ_HEADLESS=1 npx web-ext run --source-dir dist/firefox --firefox <Playwright's Firefox 142.0.1>`
  reported "Installed ... as a temporary add-on" with no manifest error, so Firefox accepts
  the package. That is all: the popup was not opened in Firefox, and whether the optional
  permission flow and `scripting.registerContentScripts` behave exactly as in Chrome is
  **untested**. To check by hand: `npx web-ext run --source-dir dist/firefox`, open the popup,
  tick "Always", accept the prompt, and open a page containing
  `<time datetime="2026-12-10T12:48:57Z">`. This run is not part of `npm test`.
- Edge, Brave, Opera, Safari (Safari would need Xcode's converter; no attempt was made).
- Chrome's stable channel (Chrome for Testing 151 was used) and Chrome below 151.
- Packaging (`web-ext build`, a Chrome `.zip`/`.crx`) and any store review.
- The toolbar popup opened *as a popup*: the tests open `popup.html` as a tab, which runs the
  same page but not the popup window's sizing. Its appearance was checked by eye from
  screenshots in light and dark schemes, not by any automated comparison.
- Screen readers. Pages with thousands of `<time>` elements (no performance measurement).

## Notes

- Licence: the owner has not chosen one; `package.json` says `UNLICENSED`. The two bundled fonts
  are SIL Open Font License 1.1 and their licence texts are shipped in `fonts/`.
- The Firefox manifest declares the add-on id `extension@earthmetrictime.com` and
  `data_collection_permissions: none`. The id is a placeholder the owner may wish to change
  before any submission.
- A new-tab override cannot be made optional at run time (it is a static manifest key), hence
  the separate `-newtab` builds.
