// Toolbar popup: live clock, facts, two-way converter, and the opt-in page annotation.
// No network, no storage permission: the one preference (digits) lives in this page's localStorage.
(function () {
  "use strict";
  const $ = (id) => document.getElementById(id);
  const api = globalThis.chrome;
  const SCRIPT_ID = "emt-annotate";
  const ALL = { origins: ["<all_urls>"] };

  // ---------- preferences ----------
  let precision = 3;
  try {
    if (localStorage.getItem("emt.precision") === "5") precision = 5;
  } catch (_) { /* private mode: keep the default */ }
  $("precision").value = String(precision);
  $("precision").addEventListener("change", () => {
    precision = $("precision").value === "5" ? 5 : 3;
    try { localStorage.setItem("emt.precision", String(precision)); } catch (_) { /* ignore */ }
    restart();
  });

  // ---------- the clock ----------
  const dial = EMTDial.createDial($("dial"), { numerals: false });
  let timer;

  function show(now) {
    const f = EMT.ms.fields(now);
    const text = EMT.ms.stamp(now, precision);
    const at = text.indexOf(".");
    $("stamp").replaceChildren(text.slice(0, at), Object.assign(document.createElement("span"), { className: "frac", textContent: text.slice(at) }));
    $("stamp").setAttribute("aria-label", EMT.clockLabel(now, "stamp"));
    $("weekday").textContent = EMT.WEEKDAY_NAMES[f.weekday];
    $("time").textContent = EMT.ms.time(now, 3);
    $("utc").textContent = new Date(now).toISOString().slice(0, 19).replace("T", " ") + " UTC";
    // labels count from 1 (SPEC 3a): week 50, Q4, ISO weekday 4 = Thursday
    const L = EMT.labels(f.weekYear, f.day);
    $("f-weekday").textContent = L.weekdayName.slice(0, 3) + " · " + L.isoWeekday;
    $("f-week").textContent = L.isoWeek + " of " + (f.longYear ? 53 : 52);
    $("f-quarter").textContent = L.leapWeek ? "leap week" : "Q" + L.quarterNumber + " · wk " + L.weekOfQuarter;
    $("f-words").textContent = EMT.words(f.weekYear, f.day);
    dial.update({ frac: f.msOfDay / 86400000, week: f.week, weeks: f.longYear ? 53 : 52, label: EMT.clockLabel(now, "time") });
  }
  function tick() {
    const now = Date.now();
    show(now);
    timer = setTimeout(tick, Math.max(EMT.ms.untilNextTick(now, precision), 16));
  }
  function restart() {
    clearTimeout(timer);
    if (!document.hidden) tick();
  }
  document.addEventListener("visibilitychange", restart);
  restart();

  // ---------- the converter: three linked fields ----------
  const emtIn = $("c-emt"), utcIn = $("c-utc"), localIn = $("c-local"), note = $("c-note");
  const pad = (n, w) => String(n).padStart(w || 2, "0");

  function localValue(t) {
    const d = t.toDate();
    return pad(d.getFullYear(), 4) + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate()) + "T" +
      pad(d.getHours()) + ":" + pad(d.getMinutes()) + ":" + pad(d.getSeconds());
  }
  function isoValue(t) {
    return t.toIso(9).replace(/\.?0+Z$/, "Z");
  }
  function say(text, bad) {
    note.textContent = text;
    note.classList.toggle("bad", !!bad);
  }
  function fill(t, from) {
    for (const input of [emtIn, utcIn, localIn]) input.removeAttribute("aria-invalid");
    if (from !== emtIn) emtIn.value = t.stamp(precision);
    if (from !== utcIn) utcIn.value = isoValue(t);
    if (from !== localIn) {
      try { localIn.value = localValue(t); } catch (_) { localIn.value = ""; }
    }
    say(t.words("display") + " · " + t.words() + " · " + t.spoken());
  }
  function fail(input, message) {
    input.setAttribute("aria-invalid", "true");
    say(message, true);
  }
  emtIn.addEventListener("input", () => {
    const v = emtIn.value.trim();
    if (!v) return say("");
    try {
      fill(EMT.parseUrl(v), emtIn);
    } catch (_) {
      fail(emtIn, "Not a stamp. Try 2026@346.534 or mjd61384.534");
    }
  });
  utcIn.addEventListener("input", () => {
    const v = utcIn.value.trim();
    if (!v) return say("");
    try {
      fill(EMT.fromIso(v), utcIn);
    } catch (_) {
      fail(utcIn, "Not ISO 8601. Try 2026-12-10T12:48:57Z");
    }
  });
  localIn.addEventListener("input", () => {
    if (!localIn.value) return say("");
    const d = new Date(localIn.value);
    if (Number.isNaN(d.getTime())) return fail(localIn, "Not a date");
    fill(EMT.fromDate(d), localIn);
  });
  $("c-now").addEventListener("click", () => fill(EMT.now(), null));
  $("c-copy").addEventListener("click", async () => {
    const text = emtIn.value.trim() || EMT.ms.stamp(Date.now(), precision);
    try {
      await navigator.clipboard.writeText(text);
      say("Copied " + text);
    } catch (_) {
      say("Could not copy", true);
    }
  });

  // ---------- annotation of <time datetime> elements (opt-in) ----------
  const always = $("annotate-always"), onceNote = $("annotate-note");
  const scripting = api && api.scripting, permissions = api && api.permissions;
  if (!scripting || !permissions) {
    always.disabled = $("annotate-once").disabled = true; // opened outside the extension
    return;
  }

  async function isAlwaysOn() {
    const granted = await permissions.contains(ALL);
    const registered = await scripting.getRegisteredContentScripts({ ids: [SCRIPT_ID] });
    return granted && registered.length > 0;
  }
  async function setAlways(on) {
    const registered = await scripting.getRegisteredContentScripts({ ids: [SCRIPT_ID] });
    if (on) {
      if (registered.length === 0) {
        await scripting.registerContentScripts([{
          id: SCRIPT_ID, matches: ["<all_urls>"], js: ["content.js"], runAt: "document_idle",
          persistAcrossSessions: true,
        }]);
      }
    } else {
      if (registered.length) await scripting.unregisterContentScripts({ ids: [SCRIPT_ID] });
      await permissions.remove(ALL).catch(() => false);
    }
  }
  always.addEventListener("change", async () => {
    try {
      if (always.checked) {
        // must be the first asynchronous call in the click, or the browser refuses the prompt
        const granted = await permissions.request(ALL);
        if (granted) await setAlways(true);
        always.checked = granted && await isAlwaysOn();
      } else {
        await setAlways(false);
        always.checked = false;
      }
    } catch (e) {
      always.checked = false;
      onceNote.textContent = String(e && e.message || e);
    }
  });
  isAlwaysOn().then((on) => { always.checked = on; }, () => {});

  $("annotate-once").addEventListener("click", async () => {
    try {
      const tabs = await api.tabs.query({ active: true, currentWindow: true });
      const results = await scripting.executeScript({ target: { tabId: tabs[0].id }, files: ["content.js"] });
      const n = results && results[0] && results[0].result;
      onceNote.textContent = typeof n === "number" ? n + " time element" + (n === 1 ? "" : "s") + " annotated" : "Done";
    } catch (_) {
      onceNote.textContent = "This page cannot be annotated";
    }
  });
  globalThis.__emtPopup = { setAlways: setAlways, isAlwaysOn: isAlwaysOn };
})();
