// The clock page (opened from the popup; the new-tab page in the "-newtab" builds).
(function () {
  "use strict";
  const $ = (id) => document.getElementById(id);
  const dial = EMTDial.createDial($("dial"));
  const PRECISION = 5;
  let timer;

  function tick() {
    const now = Date.now();
    const f = EMT.ms.fields(now);
    const text = EMT.ms.stamp(now, PRECISION);
    const at = text.indexOf(".");
    $("stamp").replaceChildren(text.slice(0, at), Object.assign(document.createElement("span"), { className: "frac", textContent: text.slice(at) }));
    const label = EMT.clockLabel(now, "stamp");
    if ($("stamp").getAttribute("aria-label") !== label) $("stamp").setAttribute("aria-label", label);
    // "Thursday · week 50 · Q4" and "the 11th Thursday of Q4 2026": labels count from 1
    $("display").textContent = EMT.words(f.weekYear, f.day, "display");
    $("words").textContent = EMT.words(f.weekYear, f.day);
    $("said").textContent = EMT.ms.spoken(now);
    $("utc").textContent = new Date(now).toISOString().slice(0, 19).replace("T", " ") + " UTC";
    dial.update({ frac: f.msOfDay / 86400000, week: f.week, weeks: f.longYear ? 53 : 52, label: EMT.clockLabel(now, "time") });
    document.title = EMT.ms.stamp(now, 3);
    timer = setTimeout(tick, Math.max(EMT.ms.untilNextTick(now, PRECISION), 16));
  }
  function restart() {
    clearTimeout(timer);
    if (!document.hidden) tick();
  }
  document.addEventListener("visibilitychange", restart);
  restart();
})();
