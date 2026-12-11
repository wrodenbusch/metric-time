// The built extension, loaded unpacked into real Chromium (Playwright driving the browser's
// own extension system): the popup renders and converts, nothing touches pages by default,
// and the annotation works on a fixture page once enabled. Static checks cover all four builds.
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { cpSync, existsSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { homedir, tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const dist = join(root, "dist");
const BUILDS = ["chrome", "firefox", "chrome-newtab", "firefox-newtab"];
const fixture = readFileSync(join(root, "test", "fixtures", "page.html"), "utf8");

function files(dir) {
  return readdirSync(dir).flatMap((f) => (statSync(join(dir, f)).isDirectory() ? files(join(dir, f)) : [join(dir, f)]));
}

// ------------------------------------------------------------------ static checks, every build

test("manifests: minimum permissions, nothing on by default", () => {
  for (const name of BUILDS) {
    const m = JSON.parse(readFileSync(join(dist, name, "manifest.json"), "utf8"));
    assert.strictEqual(m.manifest_version, 3, name);
    assert.deepStrictEqual(m.permissions, ["activeTab", "scripting"], name);
    assert.deepStrictEqual(m.optional_host_permissions, ["<all_urls>"], name);
    for (const key of ["host_permissions", "content_scripts", "background", "web_accessible_resources",
      "externally_connectable", "content_security_policy", "optional_permissions"]) {
      assert.ok(!(key in m), `${name} manifest has ${key}`);
    }
    assert.strictEqual("chrome_url_overrides" in m, name.endsWith("-newtab"), name);
    assert.strictEqual("browser_specific_settings" in m, name.startsWith("firefox"), name);
    for (const icon of Object.values(m.icons)) {
      const png = readFileSync(join(dist, name, icon));
      assert.deepStrictEqual([...png.subarray(0, 8)], [137, 80, 78, 71, 13, 10, 26, 10], icon);
    }
    assert.ok(existsSync(join(dist, name, m.action.default_popup)));
  }
});

test("no remote code, no network, no analytics, no eval: every shipped file", () => {
  for (const name of BUILDS) {
    for (const file of files(join(dist, name))) {
      if (/\.(png|woff2)$/.test(file) || /LICENSE\.txt$/.test(file)) continue;
      const text = readFileSync(file, "utf8");
      const urls = (text.match(/https?:\/\/[^\s"'<>)]+/g) ?? [])
        .filter((u) => !/^http:\/\/www\.w3\.org\/2000\/svg$/.test(u) && !/^https:\/\/earthmetrictime\.org\/?$/.test(u));
      assert.deepStrictEqual(urls, [], `${file} mentions a URL`);
      for (const banned of [/\bfetch\s*\(/, /XMLHttpRequest/, /WebSocket/, /sendBeacon/, /\beval\s*\(/, /new Function\b/,
        /importScripts/, /<script[^>]+src=["'](?:https?:)?\/\//, /document\.cookie/, /chrome\.storage/, /chrome\.cookies/,
        /chrome\.webRequest/, /chrome\.history/]) {
        assert.ok(!banned.test(text), `${file} contains ${banned}`);
      }
    }
    for (const page of ["popup.html", "newtab.html"]) {
      const html = readFileSync(join(dist, name, page), "utf8");
      assert.ok(!/<script(?![^>]*\bsrc=)[^>]*>\s*\S/.test(html), `${page} has an inline script`);
      assert.ok(!/\son[a-z]+=/.test(html), `${page} has an inline event handler`);
      for (const [, src] of html.matchAll(/<script[^>]+src="([^"]+)"/g)) assert.ok(existsSync(join(dist, name, src)), src);
    }
  }
});

test("the bundled library is the one built in libs/js", () => {
  const lib = readFileSync(join(root, "..", "..", "libs", "js", "dist", "emt.min.js"));
  for (const name of BUILDS) assert.ok(readFileSync(join(dist, name, "emt.min.js")).equals(lib), name);
  assert.ok(statSync(join(dist, "chrome", "content.js")).size < 12_000);
});

// ------------------------------------------------------------------ in the browser

function findChromium() {
  const candidates = [process.env.CHROMIUM_BIN];
  const cache = join(homedir(), ".cache", "ms-playwright");
  if (existsSync(cache)) {
    for (const dir of readdirSync(cache).sort().reverse()) {
      if (/^chromium-[0-9]+$/.test(dir)) {
        for (const sub of readdirSync(join(cache, dir))) candidates.push(join(cache, dir, sub, "chrome"));
      }
    }
  }
  return candidates.find((p) => p && existsSync(p));
}

/** The id Chromium gives an unpacked extension: derived from its absolute path. */
function extensionId(path) {
  const hex = createHash("sha256").update(path).digest("hex").slice(0, 32);
  return [...hex].map((c) => String.fromCharCode(97 + parseInt(c, 16))).join("");
}

const chromium = findChromium();
const skip = chromium ? false : "no Chromium binary found (set CHROMIUM_BIN)";
let context, server, origin, work, extDir, grantedDir, id;

async function launch(dir) {
  const { chromium: pw } = await import("playwright-core");
  const profile = mkdtempSync(join(work, "profile-"));
  return pw.launchPersistentContext(profile, {
    executablePath: chromium,
    headless: true,
    args: ["--headless=new", `--disable-extensions-except=${dir}`, `--load-extension=${dir}`, "--no-sandbox"],
  });
}

before(async () => {
  if (skip) return;
  work = mkdtempSync(join(tmpdir(), "emt-ext-"));
  extDir = join(work, "chrome");
  cpSync(join(dist, "chrome"), extDir, { recursive: true });
  // A second copy in which the fixture origin is already granted. This stands in for the user
  // accepting the browser's permission prompt, which cannot be clicked from a test.
  grantedDir = join(work, "chrome-granted");
  cpSync(join(dist, "chrome"), grantedDir, { recursive: true });
  server = createServer((req, res) => {
    res.writeHead(200, { "content-type": "text/html; charset=utf-8" });
    res.end(fixture);
  });
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  origin = `http://127.0.0.1:${server.address().port}`;
  const m = JSON.parse(readFileSync(join(grantedDir, "manifest.json"), "utf8"));
  m.host_permissions = ["http://127.0.0.1/*"];
  writeFileSync(join(grantedDir, "manifest.json"), JSON.stringify(m));
  context = await launch(extDir);
  id = extensionId(extDir);
});

after(async () => {
  await context?.close();
  await new Promise((r) => (server ? server.close(r) : r()));
  if (work) rmSync(work, { recursive: true, force: true });
});

const STAMP = /^[0-9]{4}@[0-9]{3}\.[0-9]{3}$/;

test("popup: renders the live clock, the facts and the dial", { skip }, async () => {
  const page = await context.newPage();
  const errors = [];
  page.on("pageerror", (e) => errors.push(String(e)));
  page.on("console", (m) => { if (m.type() === "error") errors.push(m.text()); });
  await page.goto(`chrome-extension://${id}/popup.html`);
  const read = () => page.evaluate(() => ({
    stamp: document.getElementById("stamp").textContent,
    label: document.getElementById("stamp").getAttribute("aria-label"),
    weekday: document.getElementById("weekday").textContent,
    time: document.getElementById("time").textContent,
    fWeekday: document.getElementById("f-weekday").textContent,
    fWeek: document.getElementById("f-week").textContent,
    fQuarter: document.getElementById("f-quarter").textContent,
    fWords: document.getElementById("f-words").textContent,
    hand: document.querySelector("#dial .hand").getAttribute("transform"),
    weeks: document.querySelectorAll("#dial .wk").length,
    now: Date.now(),
    expected: EMT.ms.stamp(Date.now(), 3),
    fields: EMT.ms.fields(Date.now()),
    labels: (() => { const f = EMT.ms.fields(Date.now()); return EMT.labels(f.weekYear, f.day); })(),
    words: (() => { const f = EMT.ms.fields(Date.now()); return EMT.words(f.weekYear, f.day); })(),
    always: document.getElementById("annotate-always").checked,
    font: getComputedStyle(document.getElementById("stamp")).fontFamily,
    monoLoaded: document.fonts.check('16px "Plex Mono"'),
    bg: getComputedStyle(document.body).backgroundColor,
  }));
  const s = await read();
  assert.match(s.stamp, STAMP);
  assert.ok([s.expected, undefined].includes(s.stamp) || Math.abs(Number(s.stamp.slice(-3)) - Number(s.expected.slice(-3))) <= 1);
  assert.match(s.label, /^[0-9]{4} day [0-9]{1,3}, [a-z]+ [a-z -]+ E M T$/);
  assert.match(s.time, /^[0-9]{3}emt$/);
  // 1-based labels (SPEC 3a): ISO weekday, ISO week, Q1-Q4 and week of the quarter
  assert.strictEqual(s.fWeekday, `${s.weekday.slice(0, 3)} · ${s.fields.weekday + 1}`);
  assert.strictEqual(s.fWeek, `${s.fields.week + 1} of ${s.fields.longYear ? 53 : 52}`);
  assert.strictEqual(s.fQuarter, s.fields.leapWeek ? "leap week"
    : `Q${s.fields.quarter + 1} · wk ${Math.floor((s.fields.day % 91) / 7) + 1}`);
  assert.strictEqual(s.labels.isoWeek, s.fields.week + 1);
  assert.strictEqual(s.fWords, s.words);
  assert.match(s.fWords, /^(the [0-9]{1,2}(st|nd|rd|th) [A-Z][a-z]+day of Q[1-4]|leap [A-Z][a-z]+day) [0-9]{4}$/);
  const angle = Number(/rotate\(([0-9.]+)\)/.exec(s.hand)[1]);
  assert.ok(Math.abs(angle - (s.fields.msOfDay / 86_400_000) * 360) < 1, `hand at ${angle}`);
  assert.strictEqual(s.weeks, s.fields.longYear ? 53 : 52);
  assert.strictEqual(s.always, false, "annotation must be off by default");
  assert.match(s.font, /Plex Mono/);
  assert.strictEqual(s.monoLoaded, true, "the bundled font did not load");
  // 5 digits tick every 0.864 s: the display must move
  await page.selectOption("#precision", "5");
  const first = await page.textContent("#stamp");
  assert.match(first, /^[0-9]{4}@[0-9]{3}\.[0-9]{5}$/);
  await page.waitForFunction((t) => document.getElementById("stamp").textContent !== t, first, { timeout: 5000 });
  assert.deepStrictEqual(errors, []);
  await page.close();
});

test("popup: the converter works in every direction and rejects nonsense", { skip }, async () => {
  const page = await context.newPage();
  await page.goto(`chrome-extension://${id}/popup.html`);
  const get = () => page.evaluate(() => ({
    emt: document.getElementById("c-emt").value, utc: document.getElementById("c-utc").value,
    local: document.getElementById("c-local").value, note: document.getElementById("c-note").textContent,
    bad: [...document.querySelectorAll('[aria-invalid="true"]')].map((e) => e.id),
    offset: new Date(1796906937600).getTimezoneOffset(),
  }));
  // the digits preference set in the previous popup persists (this page's own localStorage)
  assert.strictEqual(await page.inputValue("#precision"), "5");
  await page.selectOption("#precision", "3");
  await page.fill("#c-emt", "2026@346.534");
  let v = await get();
  assert.strictEqual(v.utc, "2026-12-10T12:48:57.6Z");
  const local = new Date(1796906937600 - v.offset * 60_000).toISOString().slice(0, 19);
  assert.strictEqual(v.local, local);
  assert.strictEqual(v.note, "Thursday · week 50 · Q4 · the 11th Thursday of Q4 2026 · five thirty-four E M T");
  await page.fill("#c-utc", "2027-01-01T00:00:00Z");
  v = await get();
  assert.strictEqual(v.emt, "2026@368.000");
  assert.strictEqual(v.note, "Friday · leap week · leap Friday 2026 · zero hundred E M T");
  await page.fill("#c-utc", "2026-12-10T21:48:57.6+09:00");
  assert.strictEqual((await get()).emt, "2026@346.534");
  await page.fill("#c-local", local);
  v = await get();
  assert.strictEqual(v.emt, "2026@346.533"); // the picker has whole seconds: 12:48:57 is still milliday 533
  assert.strictEqual(v.utc, "2026-12-10T12:48:57Z");
  await page.fill("#c-emt", "mjd61384.534");
  assert.strictEqual((await get()).utc, "2026-12-10T12:48:57.6Z");
  await page.fill("#c-emt", "2026%40346.534");
  assert.strictEqual((await get()).utc, "2026-12-10T12:48:57.6Z");
  for (const bad of ["2025@364", "someone@example.org", "534", "2026@346.534 x"]) {
    await page.fill("#c-emt", bad);
    v = await get();
    assert.deepStrictEqual(v.bad, ["c-emt"], bad);
    assert.match(v.note, /^Not a stamp/);
  }
  await page.fill("#c-utc", "yesterday");
  assert.deepStrictEqual((await get()).bad.includes("c-utc"), true);
  await page.click("#c-now");
  v = await get();
  assert.match(v.emt, STAMP);
  assert.deepStrictEqual(v.bad, []);
  await page.close();
});

test("clock page: renders and is the new-tab page only in the -newtab build", { skip }, async () => {
  const page = await context.newPage();
  const errors = [];
  page.on("pageerror", (e) => errors.push(String(e)));
  await page.goto(`chrome-extension://${id}/newtab.html`);
  assert.match(await page.textContent("#stamp"), /^[0-9]{4}@[0-9]{3}\.[0-9]{5}$/);
  assert.match(await page.textContent("#said"), /E M T$/);
  const shown = await page.evaluate(() => {
    const f = EMT.ms.fields(Date.now());
    return { display: document.getElementById("display").textContent, words: document.getElementById("words").textContent,
      want: [EMT.words(f.weekYear, f.day, "display"), EMT.words(f.weekYear, f.day)] };
  });
  assert.deepStrictEqual([shown.display, shown.words], shown.want);
  assert.match(shown.display, /^[A-Z][a-z]+day · (week [0-9]{1,2} · Q[1-4]|leap week)$/);
  assert.match(await page.title(), STAMP);
  assert.strictEqual(await page.locator("#dial text").count(), 10); // .0 to .9
  assert.deepStrictEqual(errors, []);
  await page.close();
  const tab = await context.newPage();
  await tab.goto("chrome://newtab/");
  assert.strictEqual(await tab.locator("#stamp").count(), 0, "the normal build must not take over the new tab");
  await tab.close();
});

const readFixture = (page) => page.evaluate(() => Object.fromEntries([...document.querySelectorAll("time")].map((t) =>
  [t.id, { title: t.getAttribute("title"), emt: t.getAttribute("data-emt"), text: t.textContent }])));

test("by default the extension does not touch pages, and cannot", { skip }, async () => {
  const page = await context.newPage();
  await page.goto(origin);
  await page.waitForTimeout(500);
  const before = await readFixture(page);
  for (const [key, t] of Object.entries(before)) {
    assert.strictEqual(t.emt, null, key);
    assert.strictEqual(t.title, key === "offset" ? "Edited in Tokyo" : null, key);
  }
  const popup = await context.newPage();
  await popup.goto(`chrome-extension://${id}/popup.html`);
  const state = await popup.evaluate(async () => ({
    granted: await chrome.permissions.contains({ origins: ["<all_urls>"] }),
    registered: (await chrome.scripting.getRegisteredContentScripts()).length,
    all: await chrome.permissions.getAll(),
  }));
  assert.strictEqual(state.granted, false);
  assert.strictEqual(state.registered, 0);
  assert.deepStrictEqual(state.all.origins, []);
  assert.deepStrictEqual(state.all.permissions.sort(), ["activeTab", "scripting"]);
  // without the user's grant the browser refuses to inject, even if asked directly
  const refused = await popup.evaluate(async (url) => {
    const [tab] = await chrome.tabs.query({ url: url + "/*" }).catch(() => []);
    const tabs = tab ? [tab] : await chrome.tabs.query({});
    const results = await Promise.allSettled(tabs.map((t) => chrome.scripting.executeScript({ target: { tabId: t.id }, files: ["content.js"] })));
    return results.filter((r) => r.status === "fulfilled").length;
  }, origin);
  assert.strictEqual(refused, 0, "content.js was injected without any grant");
  assert.deepStrictEqual(await readFixture(page), before);
  await popup.close();
  await page.close();
});

test("annotation, once enabled: only <time datetime> instants, tooltip only, follows page changes", { skip }, async () => {
  const granted = await launch(grantedDir);
  try {
    const gid = extensionId(grantedDir);
    const popup = await granted.newPage();
    await popup.goto(`chrome-extension://${gid}/popup.html`);
    // the real "always" switch, with the browser's prompt answered "allow" on the user's behalf
    await popup.evaluate(() => { chrome.permissions.request = async () => true; chrome.permissions.contains = async () => true; });
    await popup.click("#annotate-always");
    await popup.waitForFunction(async () => (await chrome.scripting.getRegisteredContentScripts()).length === 1);
    const reg = await popup.evaluate(() => chrome.scripting.getRegisteredContentScripts());
    assert.deepStrictEqual([reg[0].id, reg[0].js, reg[0].matches, reg[0].persistAcrossSessions],
      ["emt-annotate", ["content.js"], ["<all_urls>"], true]);
    assert.strictEqual(await popup.isChecked("#annotate-always"), true);

    const page = await granted.newPage();
    const errors = [];
    page.on("pageerror", (e) => errors.push(String(e)));
    await page.goto(origin);
    await page.waitForFunction(() => document.getElementById("utc").hasAttribute("data-emt"), null, { timeout: 5000 });
    let t = await readFixture(page);
    assert.deepStrictEqual([t.utc.title, t.utc.emt], ["2026@346.534", "2026@346.534"]);
    assert.strictEqual(t.offset.title, "Edited in Tokyo · 2026@346.534"); // an existing tooltip is kept
    assert.strictEqual(t.newyear.title, "2026@368.000"); // 1 January 2027 is week-year 2026
    for (const key of ["date", "local", "duration", "week", "leap", "none"]) {
      assert.deepStrictEqual([t[key].title, t[key].emt], [null, null], `${key} is not an instant and must be left alone`);
    }
    // visible text is never changed, and prose is never scanned
    assert.strictEqual(t.utc.text, "10 December 2026");
    assert.strictEqual(await page.textContent("#prose"), "Plain text 2026-12-10T12:48:57Z and someone@example.org must be left alone.");
    assert.strictEqual(await page.evaluate(() => document.querySelectorAll("[data-emt]").length), 3);
    assert.strictEqual(await page.evaluate(() => typeof window.EMT + typeof window.__emtAnnotate), "undefinedundefined"); // nothing leaks into the page

    // elements added later, and datetime attributes that change
    await page.evaluate(() => {
      document.getElementById("later").innerHTML = '<span><time id="added" datetime="1970-01-01T00:00:00Z">epoch</time></span>';
      document.getElementById("utc").setAttribute("datetime", "2026-12-11T00:00:00Z");
      document.getElementById("offset").setAttribute("datetime", "2026-12-10");
    });
    await page.waitForFunction(() => document.getElementById("added")?.hasAttribute("data-emt"), null, { timeout: 5000 });
    t = await readFixture(page);
    assert.strictEqual(t.added.title, "1970@003.000");
    assert.strictEqual(t.utc.title, "2026@347.000");
    assert.deepStrictEqual([t.offset.title, t.offset.emt], ["Edited in Tokyo", null]); // restored when no longer an instant
    assert.deepStrictEqual(errors, []);

    // "Annotate this page" path: running the script again is harmless and reports the count
    const count = await popup.evaluate(async (url) => {
      const [tab] = await chrome.tabs.query({ url: url + "/*" });
      const [r] = await chrome.scripting.executeScript({ target: { tabId: tab.id }, files: ["content.js"] });
      return r.result;
    }, origin);
    assert.strictEqual(count, 3);
    assert.strictEqual((await readFixture(page)).utc.title, "2026@347.000");

    // switching it off unregisters the script: a fresh load is untouched
    await popup.click("#annotate-always");
    await popup.waitForFunction(async () => (await chrome.scripting.getRegisteredContentScripts()).length === 0);
    const fresh = await granted.newPage();
    await fresh.goto(origin);
    await fresh.waitForTimeout(500);
    assert.strictEqual((await readFixture(fresh)).utc.emt, null);
  } finally {
    await granted.close();
  }
});

test("-newtab build: the clock is the new-tab page", { skip }, async () => {
  const dir = join(work, "chrome-newtab");
  cpSync(join(dist, "chrome-newtab"), dir, { recursive: true });
  const ctx = await launch(dir);
  try {
    const tab = await ctx.newPage();
    await tab.goto("chrome://newtab/");
    await tab.waitForSelector("#stamp", { timeout: 5000 });
    assert.match(await tab.textContent("#stamp"), /^[0-9]{4}@[0-9]{3}\.[0-9]{5}$/);
  } finally {
    await ctx.close();
  }
});
