// The single-file browser build, dist/emt.min.js, executed two ways:
//   1. in jsdom (always): global, element upgrade, ticking, pause when hidden, detach;
//   2. in real headless Chromium (when a binary is found; otherwise skipped and reported).
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, test } from "node:test";
import { pathToFileURL } from "node:url";
import { JSDOM } from "jsdom";
import { pkgRoot, vectors } from "./helpers.mjs";

const bundlePath = join(pkgRoot, "dist", "emt.min.js");
const bundle = readFileSync(bundlePath, "utf8");
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const open = new Set();

/** A jsdom page that loads the bundle the way a site would: a classic <script>. */
function page(html) {
  const dom = new JSDOM(`<!doctype html><html><body>${html}</body></html>`, {
    runScripts: "dangerously", pretendToBeVisual: true,
  });
  const script = dom.window.document.createElement("script");
  script.textContent = bundle;
  dom.window.document.head.append(script);
  open.add(dom.window);
  return dom;
}

// a failed assertion must not leave a ticking window behind (the run would never end)
afterEach(() => {
  for (const w of open) w.close();
  open.clear();
});

test("bundle is one self-contained minified file", () => {
  assert.ok(bundle.length < 40_000, `emt.min.js is ${bundle.length} bytes`);
  assert.ok(!/\brequire\(|\bimport\s/.test(bundle));
  assert.ok(bundle.startsWith("/*! earthmetrictime"));
});

test("jsdom: the global EMT is the class, with the whole API attached", () => {
  const { window } = page("");
  const EMT = window.EMT;
  assert.strictEqual(typeof EMT, "function");
  assert.match(EMT.now().stamp(3), /^[0-9]{4}@[0-9]{3}\.[0-9]{3}$/);
  assert.strictEqual(EMT.parse("2026@346.534").toDate().toISOString(), "2026-12-10T12:48:57.600Z");
  assert.strictEqual(EMT.ms.stamp(1796906937600, 3), "2026@346.534");
  assert.strictEqual(EMT.fromDate(new window.Date(Date.UTC(2027, 0, 1))).stamp(3), "2026@368.000");
  assert.strictEqual(EMT.Duration.of({ millidays: 62, microdays: 500 }).format("md", 1), "62.5md");
  assert.strictEqual(EMT.isStamp("2026@346.534"), true);
  assert.strictEqual(EMT.renderClock(1796906937600, "clock", 3), ".534");
  assert.strictEqual(EMT.year, undefined);
  assert.strictEqual(EMT.api.parse("1970@003"), 0n);       // functional API, bigint
  assert.strictEqual(EMT.parse("1970@003").unixNs, 0n);    // class static, not shadowed
  assert.strictEqual(EMT.formatStamp(0n, 3), "1970@003.000");
  // the full vectors through the minified build
  let n = 0;
  for (const row of vectors.instants) {
    const t = new EMT(BigInt(row.unix_ns));
    assert.strictEqual(t.stamp(9), row.stamp9);
    assert.strictEqual(t.mjd(), row.mjd5);
    assert.strictEqual(t.time(5), row.time5);
    n++;
  }
  assert.strictEqual(n, 6576);
  for (const c of vectors.parse_ok) assert.strictEqual(EMT.parse(c.input).unixNs, BigInt(c.unix_ns));
  for (const s of vectors.parse_bad) assert.throws(() => EMT.parse(s));
});

test("jsdom: <emt-clock> upgrades, renders each form, reacts to attributes", () => {
  const { window } = page(`
    <emt-clock id="a"></emt-clock>
    <emt-clock id="b" form="time" precision="5"></emt-clock>
    <emt-clock id="c" form="clock"></emt-clock>
    <emt-clock id="d" form="date"></emt-clock>
    <emt-clock id="e" form="short" precision="0"></emt-clock>
    <emt-clock id="f" form="mjd" precision="2"></emt-clock>
    <emt-clock id="g" form="restricted"></emt-clock>
    <emt-clock id="h" form="nonsense" precision="x"></emt-clock>
    <emt-clock id="i" at="2026@346.534" precision="5"></emt-clock>
    <emt-clock id="j" at="2027-01-01T00:00:00Z" form="stamp"></emt-clock>`);
  const $ = (id) => window.document.getElementById(id);
  assert.strictEqual(window.customElements.get("emt-clock"), window.EMT.EmtClockElement);
  assert.match($("a").textContent, /^[0-9]{4}@[0-9]{3}\.[0-9]{3}$/);
  assert.match($("b").textContent, /^[0-9]{3}\.[0-9]{2}emt$/);
  assert.match($("c").textContent, /^\.[0-9]{3}$/);
  assert.match($("d").textContent, /^[0-9]{4}@[0-9]{3}$/);
  assert.match($("e").textContent, /^@[0-9]{3}$/);
  assert.match($("f").textContent, /^mjd[0-9]{5}\.[0-9]{2}$/);
  assert.match($("g").textContent, /^[0-9]{4}emt[0-9]{3}\.[0-9]{3}$/);
  assert.match($("h").textContent, /^[0-9]{4}@[0-9]{3}\.[0-9]{3}$/); // bad attributes fall back to defaults
  assert.strictEqual($("i").textContent, "2026@346.53400");
  assert.strictEqual($("j").textContent, "2026@368.000");
  assert.strictEqual($("i").running, false); // a fixed instant schedules nothing
  assert.strictEqual($("a").running, true);
  assert.strictEqual($("a").getAttribute("role"), "timer");
  // the accessible name is the spoken form of SPEC section 3
  assert.strictEqual($("i").getAttribute("aria-label"), "2026 day 346, five thirty-four E M T");
  assert.strictEqual($("j").getAttribute("aria-label"), "2026 day 368, zero hundred E M T");
  assert.match($("b").getAttribute("aria-label"), /^[a-z]+ [a-z -]+ E M T$/);
  assert.match($("c").getAttribute("aria-label"), /^[a-z]+ [a-z -]+ E M T$/);
  assert.match($("d").getAttribute("aria-label"), /^[0-9]{4} day [0-9]{1,3}$/);
  assert.match($("e").getAttribute("aria-label"), /^day [0-9]{1,3}, [a-z]+ [a-z -]+ E M T$/);
  assert.match($("f").getAttribute("aria-label"), /^M J D [0-9]{5}\.[0-9]{3}$/);
  assert.strictEqual(window.EMT.clockLabel(1796906937600, "time"), "five thirty-four E M T");
  assert.strictEqual($("a").getAttribute("translate"), "no");
  $("a").setAttribute("form", "time");
  assert.match($("a").textContent, /^[0-9]{3}emt$/);
  $("a").precision = 6;
  $("a").form = "clock";
  assert.match($("a").textContent, /^\.[0-9]{6}$/);
  assert.deepStrictEqual([$("a").form, $("a").precision], ["clock", 6]);
  $("i").removeAttribute("at");
  assert.strictEqual($("i").running, true);
});

test("jsdom: <emt-clock> ticks, pauses while the page is hidden, stops when detached", async () => {
  const { window } = page(`<emt-clock id="t" form="clock" precision="7"></emt-clock>`); // 8.64 ms per step
  const el = window.document.getElementById("t");
  const first = el.textContent;
  await sleep(80);
  const second = el.textContent;
  assert.notStrictEqual(second, first, "the display did not tick");
  assert.ok(second > first || second.length === first.length);

  Object.defineProperty(window.document, "hidden", { configurable: true, get: () => true });
  window.document.dispatchEvent(new window.Event("visibilitychange"));
  assert.strictEqual(el.running, false, "still scheduled while hidden");
  const frozen = el.textContent;
  await sleep(60);
  assert.strictEqual(el.textContent, frozen, "ticked while hidden");

  Object.defineProperty(window.document, "hidden", { configurable: true, get: () => false });
  window.document.dispatchEvent(new window.Event("visibilitychange"));
  assert.strictEqual(el.running, true);
  assert.notStrictEqual(el.textContent, frozen, "did not catch up on becoming visible");
  await sleep(40);

  el.remove();
  assert.strictEqual(el.running, false, "still scheduled after removal");
  const last = el.textContent;
  await sleep(40);
  assert.strictEqual(el.textContent, last);
  window.document.body.append(el);
  assert.strictEqual(el.running, true);
  el.remove();
});

function findChromium() {
  const candidates = [process.env.CHROMIUM_BIN];
  const cache = join(homedir(), ".cache", "ms-playwright");
  if (existsSync(cache)) {
    for (const dir of readdirSync(cache).sort().reverse()) {
      if (dir.startsWith("chromium_headless_shell-")) {
        for (const sub of readdirSync(join(cache, dir))) candidates.push(join(cache, dir, sub, "chrome-headless-shell"));
      }
    }
  }
  candidates.push("/usr/bin/google-chrome", "/usr/bin/chromium");
  return candidates.find((p) => p && existsSync(p));
}

test("real headless Chromium: the bundle runs, the element ticks", (t) => {
  const chromium = findChromium();
  if (!chromium) {
    t.skip("no Chromium binary found (set CHROMIUM_BIN)");
    return;
  }
  const dir = mkdtempSync(join(tmpdir(), "emt-browser-"));
  try {
    writeFileSync(join(dir, "emt.min.js"), bundle);
    writeFileSync(join(dir, "index.html"), `<!doctype html><meta charset="utf-8">
<emt-clock id="a"></emt-clock><emt-clock id="b" form="clock" precision="6"></emt-clock>
<emt-clock id="c" at="2026@346.534"></emt-clock>
<script src="emt.min.js"></script>
<script>
  const out = { errors: [] };
  window.onerror = (m) => out.errors.push(String(m));
  try {
    out.type = typeof EMT;
    out.fixed = EMT.parse("2026@346.534").toDate().toISOString();
    out.ms = EMT.ms.stamp(1796906937600, 3);
    out.newYear = EMT.fromDate(new Date(Date.UTC(2027, 0, 1))).stamp(3);
    out.nowOk = /^[0-9]{4}@[0-9]{3}\\.[0-9]{3}$/.test(EMT.now().stamp(3));
    out.defined = customElements.get("emt-clock") === EMT.EmtClockElement;
    out.a = document.getElementById("a").textContent;
    out.c = document.getElementById("c").textContent;
    out.b0 = document.getElementById("b").textContent;
    out.running = document.getElementById("b").running;
  } catch (e) { out.errors.push(String(e)); }
  // wait for the display to change (it steps every 86.4 ms), giving up after 4 s
  const started = Date.now();
  const poll = setInterval(() => {
    out.b1 = document.getElementById("b").textContent;
    if (out.b1 === out.b0 && Date.now() - started < 4000) return;
    clearInterval(poll);
    out.label = document.getElementById("c").getAttribute("aria-label");
    const pre = document.createElement("pre");
    pre.id = "result";
    pre.textContent = JSON.stringify(out);
    document.body.append(pre);
  }, 50);
</script>`);
    const dom = execFileSync(chromium, ["--headless", "--no-sandbox", "--disable-gpu", "--dump-dom",
      "--virtual-time-budget=6000", pathToFileURL(join(dir, "index.html")).href], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"], timeout: 60_000 });
    const m = /<pre id="result">(.*?)<\/pre>/s.exec(dom);
    assert.ok(m, "the page produced no result:\n" + dom.slice(0, 500));
    const out = JSON.parse(m[1].replace(/&quot;/g, '"').replace(/&amp;/g, "&"));
    assert.deepStrictEqual(out.errors, []);
    assert.strictEqual(out.type, "function");
    assert.strictEqual(out.fixed, "2026-12-10T12:48:57.600Z");
    assert.strictEqual(out.ms, "2026@346.534");
    assert.strictEqual(out.newYear, "2026@368.000");
    assert.strictEqual(out.nowOk, true);
    assert.strictEqual(out.defined, true);
    assert.match(out.a, /^[0-9]{4}@[0-9]{3}\.[0-9]{3}$/);
    assert.strictEqual(out.c, "2026@346.534");
    assert.strictEqual(out.label, "2026 day 346, five thirty-four E M T");
    assert.strictEqual(out.running, true);
    assert.match(out.b0, /^\.[0-9]{6}$/);
    assert.notStrictEqual(out.b1, out.b0, "the element did not tick in Chromium");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
