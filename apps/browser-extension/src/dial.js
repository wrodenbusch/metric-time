// The dial, reduced to what fits in a toolbar popup: one turning hand for the day and a ring of
// weeks for the year. As on the website, the hand is the mean Sun: it starts at the top at .0
// and goes round clockwise once a day.
(function () {
  "use strict";
  const NS = "http://www.w3.org/2000/svg";
  const RAD = Math.PI / 180;
  const pt = (r, deg) => [r * Math.sin(deg * RAD), -r * Math.cos(deg * RAD)];
  const f2 = (n) => Math.round(n * 100) / 100;

  function el(name, attrs, parent) {
    const n = document.createElementNS(NS, name);
    for (const k in attrs) n.setAttribute(k, attrs[k]);
    if (parent) parent.appendChild(n);
    return n;
  }
  function radial(r0, r1, deg) {
    const a = pt(r0, deg), b = pt(r1, deg);
    return { x1: f2(a[0]), y1: f2(a[1]), x2: f2(b[0]), y2: f2(b[1]) };
  }

  /** Builds a dial inside an <svg>. Returns { update({ frac, week, weeks }) }. */
  function createDial(svg, options) {
    const numerals = !options || options.numerals !== false;
    svg.setAttribute("viewBox", "-100 -100 200 200");
    svg.setAttribute("class", "dial");
    svg.setAttribute("role", "img");
    svg.replaceChildren();
    el("circle", { class: "face", r: 62 }, svg);
    el("circle", { class: "rim", r: 62 }, svg);
    const ticks = el("g", { "aria-hidden": "true" }, svg);
    for (let i = 0; i < 100; i++) {
      const major = i % 10 === 0;
      el("line", Object.assign({ class: "tick " + (major ? "major" : "minor") }, radial(major ? 65 : 68, major ? 76 : 73, i * 3.6)), ticks);
      if (major && numerals) {
        const p = pt(88, i * 3.6);
        el("text", { x: f2(p[0]), y: f2(p[1]) }, ticks).textContent = "." + i / 10;
      }
    }
    el("path", { class: "zero", d: "M-3 -81h6l-3 5z" }, ticks);
    const year = el("g", { "aria-hidden": "true" }, svg);
    const hand = el("g", { class: "hand", "aria-hidden": "true" }, svg);
    el("line", { x1: 0, y1: 0, x2: 0, y2: -62 }, hand);
    for (let i = 0; i < 8; i++) {
      const a = pt(5.6, i * 45), b = pt(8.2, i * 45);
      el("line", { class: "ray", x1: f2(a[0]), y1: f2(a[1] - 68), x2: f2(b[0]), y2: f2(b[1] - 68) }, hand);
    }
    el("circle", { class: "sun", cx: 0, cy: -68, r: 4 }, hand);
    el("circle", { class: "hub", r: 2.6 }, svg);

    let ringKey = "";
    function update(state) {
      hand.setAttribute("transform", "rotate(" + f2(state.frac * 360) + ")");
      const key = state.week + "/" + state.weeks;
      if (key !== ringKey) {
        ringKey = key;
        year.replaceChildren();
        for (let w = 0; w < state.weeks; w++) {
          const cls = "wk" + (w < state.week ? " done" : "") + (w === state.week ? " now" : "");
          el("line", Object.assign({ class: cls }, radial(w === state.week ? 46 : 50, 56, (w + 0.5) * 360 / state.weeks)), year);
        }
      }
      if (state.label) svg.setAttribute("aria-label", state.label);
    }
    return { update: update };
  }

  globalThis.EMTDial = { createDial: createDial };
})();
