// EMTFormat (the Intl.DateTimeFormat-shaped formatter) and the React, Vue and Svelte bindings.
// Each framework is exercised with its own renderers: server render to a string first (no DOM
// present), then hydrate / mount that exact markup in jsdom and watch for mismatch warnings.
import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { after, test } from "node:test";
import { pathToFileURL } from "node:url";
import { JSDOM } from "jsdom";
import { EMT, EMTFormat, FORMAT_FORMS, ms } from "../dist/esm/index.js";
import { pkgRoot, vectors } from "./helpers.mjs";

const sleep = (t) => new Promise((r) => setTimeout(r, t));
const FIXED = 1796906937600; // 2026@346.534
const LIVE_STAMP = /^[0-9]{4}@[0-9]{3}\.[0-9]{3}$/;

// ------------------------------------------------------------------ EMTFormat

test("EMTFormat: every form against the vectors, parts rejoin to the text", () => {
  const forms = {
    stamp: [3, "stamp3"], date: [0, "date"], time: [5, "time5"], clock: [5, "clock5"],
    short: [3, "short3"], mjd: [5, "mjd5"], restricted: [3, "restricted3"], url: [3, "url3"],
  };
  let n = 0;
  for (const row of vectors.instants) {
    const t = new EMT(BigInt(row.unix_ns));
    for (const [form, [precision, key]] of Object.entries(forms)) {
      const fmt = new EMTFormat({ form, precision });
      assert.strictEqual(fmt.format(t), row[key], `${row.unix_ns} ${form}`);
      assert.strictEqual(fmt.formatToParts(t).map((p) => p.value).join(""), row[key]);
    }
    n++;
  }
  assert.strictEqual(n, 6576);
  for (const row of vectors.spoken) {
    assert.strictEqual(new EMTFormat({ form: "spoken" }).format(row.millidays * 86_400), row.text);
  }
});

test("EMTFormat: drop-in shape of Intl.DateTimeFormat", () => {
  const fmt = new EMTFormat("en-GB", { form: "stamp", precision: 3 });
  const d = new Date(FIXED);
  assert.strictEqual(fmt.format(d), "2026@346.534");
  assert.strictEqual(fmt.format(FIXED), "2026@346.534");
  assert.strictEqual(fmt.format(EMT.fromUnixMs(FIXED)), "2026@346.534");
  assert.match(fmt.format(), LIVE_STAMP); // no argument: now, as in Intl
  assert.deepStrictEqual([d, d].map(fmt.format), ["2026@346.534", "2026@346.534"]); // bound
  assert.deepStrictEqual(fmt.formatToParts(d), [
    { type: "weekYear", value: "2026" }, { type: "literal", value: "@" }, { type: "day", value: "346" },
    { type: "literal", value: "." }, { type: "fraction", value: "534" }]);
  assert.deepStrictEqual(new EMTFormat({ form: "time", precision: 5 }).formatToParts(d), [
    { type: "millidays", value: "534" }, { type: "literal", value: "." }, { type: "fraction", value: "00" },
    { type: "literal", value: "emt" }]);
  assert.deepStrictEqual(new EMTFormat({ form: "mjd", precision: 0 }).formatToParts(d),
    [{ type: "literal", value: "mjd" }, { type: "mjdDay", value: "61384" }]);
  assert.deepStrictEqual(new EMTFormat({ form: "date" }).formatToParts(d).map((p) => p.type), ["weekYear", "literal", "day"]);
  assert.strictEqual(fmt.formatRange(d, new Date(FIXED + 86_400_000)), "2026@346.534 – 2026@347.534");
  assert.strictEqual(fmt.formatRange(d, new Date(FIXED + 5)), "2026@346.534");
  assert.deepStrictEqual(fmt.resolvedOptions(), {
    locale: "und", calendar: "emt", numberingSystem: "latn", timeZone: "UTC", form: "stamp", precision: 3 });
  assert.deepStrictEqual(new EMTFormat().resolvedOptions().precision, 3);
  assert.deepStrictEqual(EMTFormat.supportedLocalesOf(["ar-EG", "de"]), ["ar-EG", "de"]);
  assert.strictEqual(Object.prototype.toString.call(fmt), "[object EMTFormat]");
  // the locale really is ignored: ASCII digits and a full stop even where Intl would not use them
  assert.strictEqual(new EMTFormat("ar-EG", { precision: 3 }).format(d), "2026@346.534");
  assert.strictEqual(new EMTFormat(["de-DE"]).format(d), "2026@346.534");
  assert.notStrictEqual(new Intl.NumberFormat("de-DE").format(346.534), "346.534");
  assert.deepStrictEqual([...FORMAT_FORMS].sort(), ["clock", "date", "mjd", "restricted", "short", "spoken", "stamp", "time", "url"]);
  assert.throws(() => new EMTFormat({ form: "year" }), RangeError);
  assert.throws(() => new EMTFormat({ form: "time", precision: 2 }), RangeError);
  assert.throws(() => new EMTFormat({ precision: 19 }), RangeError);
  assert.throws(() => fmt.format(new Date(NaN)), RangeError);
  assert.throws(() => fmt.format(1.5), RangeError);
  assert.ok(!("year" in fmt.resolvedOptions()));
});

// ------------------------------------------------------------------ a DOM for the client halves

let dom;
const saved = {};
const GLOBALS = ["window", "document", "navigator", "HTMLElement", "Element", "Node", "Text", "Comment",
  "SVGElement", "MathMLElement", "DocumentFragment", "Event", "MutationObserver", "requestAnimationFrame",
  "cancelAnimationFrame", "getComputedStyle", "customElements", "IS_REACT_ACT_ENVIRONMENT"];

function installDom() {
  if (dom) return dom;
  dom = new JSDOM("<!doctype html><html><body></body></html>", { pretendToBeVisual: true });
  for (const name of GLOBALS) {
    saved[name] = Object.getOwnPropertyDescriptor(globalThis, name);
    const value = name === "IS_REACT_ACT_ENVIRONMENT" ? true : name === "window" ? dom.window : dom.window[name];
    Object.defineProperty(globalThis, name, { value, configurable: true, writable: true });
  }
  return dom;
}

after(() => {
  if (!dom) return;
  for (const name of GLOBALS) {
    if (saved[name]) Object.defineProperty(globalThis, name, saved[name]);
    else delete globalThis[name];
  }
  dom.window.close();
});

function setHidden(hidden) {
  Object.defineProperty(dom.window.document, "hidden", { configurable: true, get: () => hidden });
  dom.window.document.dispatchEvent(new dom.window.Event("visibilitychange"));
}

/** Runs fn while recording console.error / console.warn calls. */
async function recording(fn) {
  const calls = [];
  const { error, warn } = console;
  console.error = (...a) => calls.push(a.map(String).join(" "));
  console.warn = (...a) => calls.push(a.map(String).join(" "));
  try {
    await fn();
  } finally {
    console.error = error;
    console.warn = warn;
  }
  return calls;
}

// ------------------------------------------------------------------ React

test("React: server render, hydration without mismatch, ticking, pause, unmount", async () => {
  const React = (await import("react")).default;
  const { renderToString } = await import("react-dom/server");
  const { useEmt, EmtClock } = await import("../dist/esm/react.js");
  const h = React.createElement;

  function Hooked() {
    const { text, label, ms: at } = useEmt({ form: "time" });
    return h("span", { id: "hook", "data-label": label ?? "", "data-ms": at ?? "" }, text ?? "pending");
  }
  const App = ({ precision = 3 }) => h("div", null,
    h(EmtClock, { id: "live", className: "clock", precision }),
    h(EmtClock, { id: "fixed", at: new Date(FIXED), precision: 5 }),
    h(EmtClock, { id: "fb", form: "time", fallback: "…" }),
    h(Hooked));

  // 1. on the server (no window here): placeholders for live clocks, real text for fixed ones
  assert.strictEqual(typeof globalThis.window, "undefined");
  const html = renderToString(h(App));
  assert.ok(html.includes('<time role="timer" translate="no" id="live" class="clock">\u2007\u2007\u2007\u2007@\u2007\u2007\u2007.\u2007\u2007\u2007</time>'), html);
  assert.ok(html.includes('aria-label="2026 day 346, five thirty-four E M T" dateTime="2026-12-10T12:48:57.600Z" id="fixed">2026@346.53400</time>'), html);
  assert.ok(html.includes('id="fb">…</time>') && html.includes('data-label="" data-ms="">pending</span>'), html);
  assert.ok(!/[0-9]{4}@[0-9]{3}\.[0-9]{3}</.test(html.replace("2026@346.53400", "")), "a live time leaked into server HTML");

  // 2. hydrate that exact markup in jsdom: no warnings, then the live text appears
  installDom();
  const { hydrateRoot, createRoot } = await import("react-dom/client");
  const { act } = React;
  const container = document.createElement("div");
  container.innerHTML = html;
  document.body.append(container);
  const serverNode = container.querySelector("#live");
  let root;
  const warnings = await recording(async () => {
    await act(async () => { root = hydrateRoot(container, h(App)); });
  });
  assert.deepStrictEqual(warnings, [], "hydration produced warnings");
  const live = container.querySelector("#live");
  assert.strictEqual(live, serverNode, "the server's element was replaced instead of hydrated");
  assert.match(live.textContent, LIVE_STAMP);
  assert.match(live.getAttribute("aria-label"), /^[0-9]{4} day [0-9]{1,3}, [a-z]+ [a-z -]+ E M T$/);
  assert.strictEqual(live.getAttribute("datetime"), null);
  assert.strictEqual(container.querySelector("#fixed").textContent, "2026@346.53400");
  assert.match(container.querySelector("#fb").textContent, /^[0-9]{3}emt$/);
  assert.match(container.querySelector("#hook").textContent, /^[0-9]{3}emt$/);
  assert.match(container.querySelector("#hook").dataset.label, /E M T$/);

  // 3. the negative control: a component that renders the time directly DOES trip React
  const Naive = () => h("time", null, ms.stamp(Date.now(), 3));
  const bad = document.createElement("div");
  bad.innerHTML = "<time>1999@000.000</time>";
  document.body.append(bad);
  let badRoot;
  const mismatch = await recording(async () => {
    await act(async () => { badRoot = hydrateRoot(bad, h(Naive), { onRecoverableError: (e) => console.error(String(e)) }); });
  });
  assert.ok(mismatch.length > 0, "the test cannot detect a hydration mismatch");
  await act(async () => { badRoot.unmount(); });

  // 4. ticking (8.64 ms steps), re-rendering only when the text changes
  await act(async () => { root.render(h(App, { precision: 7 })); });
  const first = live.textContent;
  assert.match(first, /^[0-9]{4}@[0-9]{3}\.[0-9]{7}$/);
  await act(async () => { await sleep(80); });
  assert.notStrictEqual(live.textContent, first, "did not tick");

  // 5. paused while hidden, caught up when visible again
  await act(async () => { setHidden(true); });
  const frozen = live.textContent;
  await act(async () => { await sleep(60); });
  assert.strictEqual(live.textContent, frozen, "ticked while hidden");
  await act(async () => { setHidden(false); });
  assert.notStrictEqual(live.textContent, frozen);

  // 6. unmount stops everything
  await act(async () => { root.unmount(); });
  const client = document.createElement("div");
  let renders = 0;
  const Counted = () => { renders++; useEmt(); return null; };
  const r2 = createRoot(client);
  await act(async () => { r2.render(h(Counted)); });
  const before = renders;
  await act(async () => { await sleep(60); });
  assert.strictEqual(renders, before, "re-rendered although the text (86.4 s steps) cannot have changed");
  await act(async () => { r2.unmount(); });
});

// ------------------------------------------------------------------ Vue

test("Vue: server render, hydration without mismatch, ticking, reactive options, unmount", async () => {
  // the server half must run without a DOM; this test file installs one for React above, so
  // Vue's SSR is done through its own renderer, which never touches the DOM
  const { createSSRApp, h, ref, nextTick, defineComponent } = await import("vue");
  const { renderToString } = await import("vue/server-renderer");
  const { useEmt } = await import("../dist/esm/vue.js");

  const precision = ref(3);
  const Clock = defineComponent({
    setup() {
      const live = useEmt({ precision });
      const fixed = useEmt({ at: FIXED, precision: 5 });
      const time = useEmt({ form: () => "time" });
      return () => h("div", [
        h("time", { id: "live", role: "timer", "aria-label": live.label.value ?? undefined }, live.text.value ?? "pending"),
        h("time", { id: "fixed" }, fixed.text.value),
        h("span", { id: "time" }, time.text.value ?? "pending"),
      ]);
    },
  });

  const html = await renderToString(createSSRApp(Clock));
  assert.ok(html.includes('<time id="live" role="timer">pending</time>'), html);
  assert.ok(html.includes('<time id="fixed">2026@346.53400</time>') && html.includes('<span id="time">pending</span>'), html);

  installDom();
  const container = document.createElement("div");
  container.innerHTML = html;
  document.body.append(container);
  const serverNode = container.querySelector("#live");
  let app;
  const warnings = await recording(async () => {
    app = createSSRApp(Clock);
    app.mount(container);
    await nextTick();
  });
  assert.deepStrictEqual(warnings, [], "hydration produced warnings");
  const live = container.querySelector("#live");
  assert.strictEqual(live, serverNode);
  assert.match(live.textContent, LIVE_STAMP);
  assert.match(live.getAttribute("aria-label"), /E M T$/);
  assert.strictEqual(container.querySelector("#fixed").textContent, "2026@346.53400");
  assert.match(container.querySelector("#time").textContent, /^[0-9]{3}emt$/);

  // negative control: rendering the time directly does produce a hydration warning
  const Naive = defineComponent({ setup: () => () => h("time", ms.stamp(Date.now(), 3)) });
  const bad = document.createElement("div");
  bad.innerHTML = "<time>1999@000.000</time>";
  const mismatch = await recording(async () => { createSSRApp(Naive).mount(bad); await nextTick(); });
  assert.ok(mismatch.some((m) => /[Hh]ydration/.test(m)), "the test cannot detect a hydration mismatch");

  // reactive options and ticking
  precision.value = 7;
  await nextTick();
  const first = live.textContent;
  assert.match(first, /^[0-9]{4}@[0-9]{3}\.[0-9]{7}$/);
  await sleep(80);
  assert.notStrictEqual(live.textContent, first, "did not tick");
  setHidden(true);
  await nextTick();
  const frozen = live.textContent;
  await sleep(60);
  assert.strictEqual(live.textContent, frozen, "ticked while hidden");
  setHidden(false);
  await nextTick();
  assert.notStrictEqual(live.textContent, frozen);

  app.unmount();
  // outside a component: starts at once in the browser, and stop() ends it
  const loose = useEmt({ precision: 7 });
  assert.match(loose.text.value, /^[0-9]{4}@[0-9]{3}\.[0-9]{7}$/);
  loose.stop();
  const held = loose.text.value;
  await sleep(40);
  assert.strictEqual(loose.text.value, held);
});

// ------------------------------------------------------------------ Svelte

test("Svelte: the store contract, with svelte/store and a compiled component", async () => {
  installDom();
  const { emtClock } = await import("../dist/esm/svelte.js");
  const { get, derived } = await import("svelte/store");

  const fixed = emtClock({ at: FIXED, precision: 5 });
  assert.deepStrictEqual(get(fixed), { text: "2026@346.53400", label: "2026 day 346, five thirty-four E M T", ms: FIXED });
  const live = emtClock({ precision: 7 });
  assert.match(get(live).text, /^[0-9]{4}@[0-9]{3}\.[0-9]{7}$/);
  const upper = derived(emtClock({ form: "time" }), ($c) => $c.text.toUpperCase());
  assert.match(get(upper), /^[0-9]{3}EMT$/);

  const seen = [];
  const unsubscribe = live.subscribe((v) => seen.push(v.text));
  assert.strictEqual(seen.length, 1); // called synchronously, as the contract requires
  await sleep(80);
  assert.ok(seen.length > 2, `only ${seen.length} values`);
  assert.strictEqual(new Set(seen).size, seen.length, "notified without a change");
  setHidden(true);
  const paused = seen.length;
  await sleep(60);
  assert.strictEqual(seen.length, paused, "ticked while hidden");
  setHidden(false);
  assert.ok(seen.length > paused);
  unsubscribe();
  const stopped = seen.length;
  await sleep(40);
  assert.strictEqual(seen.length, stopped, "ticked after the last unsubscribe");

  // a real component, compiled by Svelte and rendered by Svelte's server and client runtimes
  const { compile } = await import("svelte/compiler");
  const source = `<script>
  import { emtClock } from "earthmetrictime/svelte";
  const clock = emtClock({ form: "time" });
  const fixed = emtClock({ at: ${FIXED} });
</script>
<time id="live" role="timer" aria-label={$clock?.label}>{$clock?.text ?? "pending"}</time>
<time id="fixed">{$fixed.text}</time>`;
  const dir = mkdtempSync(join(pkgRoot, "test", ".svelte-"));
  try {
    for (const generate of ["server", "client"]) {
      writeFileSync(join(dir, `Clock.${generate}.mjs`), compile(source, { generate, filename: "Clock.svelte" }).js.code);
    }
    const Server = (await import(pathToFileURL(join(dir, "Clock.server.mjs")).href)).default;
    const { render } = await import("svelte/server");
    const body = render(Server).body;
    assert.ok(body.includes('<time id="fixed">2026@346.534</time>'), body);
    assert.match(body, /<time id="live" role="timer"[^>]*>(pending|[0-9]{3}emt)<\/time>/);

    // Svelte's client runtime is selected by the "browser" export condition, so the client
    // half runs in a child process started with that condition and a jsdom document
    const script = `
      import { JSDOM } from "jsdom";
      const dom = new JSDOM("<!doctype html><body></body>", { pretendToBeVisual: true });
      for (const k of ["window", "document", "navigator", "HTMLElement", "Element", "Node", "Text", "Comment",
        "DocumentFragment", "Event", "MutationObserver", "requestAnimationFrame", "cancelAnimationFrame", "getComputedStyle"]) {
        Object.defineProperty(globalThis, k, { value: k === "window" ? dom.window : dom.window[k], configurable: true, writable: true });
      }
      const { mount, unmount, flushSync } = await import("svelte");
      const Client = (await import(${JSON.stringify(pathToFileURL(join(dir, "Clock.client.mjs")).href)})).default;
      const target = document.createElement("div");
      document.body.append(target);
      const component = mount(Client, { target });
      flushSync();
      const live = target.querySelector("#live");
      const out = { live: live.textContent, label: live.getAttribute("aria-label"), fixed: target.querySelector("#fixed").textContent };
      await unmount(component);
      console.log(JSON.stringify(out));
      dom.window.close();`;
    writeFileSync(join(dir, "client-run.mjs"), script);
    const { execFileSync } = await import("node:child_process");
    const out = JSON.parse(execFileSync(process.execPath, ["--conditions=browser", join(dir, "client-run.mjs")],
      { encoding: "utf8", timeout: 60_000 }).trim().split("\n").pop());
    assert.match(out.live, /^[0-9]{3}emt$/);
    assert.match(out.label, /E M T$/);
    assert.strictEqual(out.fixed, "2026@346.534");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("Svelte store on the server (no window): null for a live clock, text for a fixed one", async () => {
  // run in a child process so that no DOM globals from the tests above are present
  const { execFileSync } = await import("node:child_process");
  const code = `
    import { emtClock } from ${JSON.stringify(pathToFileURL(join(pkgRoot, "dist/esm/svelte.js")).href)};
    const out = [];
    emtClock().subscribe((v) => out.push(v))();
    emtClock({ at: ${FIXED} }).subscribe((v) => out.push(v.text))();
    console.log(JSON.stringify(out));`;
  const out = execFileSync(process.execPath, ["--input-type=module", "-e", code], { encoding: "utf8" });
  assert.deepStrictEqual(JSON.parse(out), [null, "2026@346.534"]);
});
