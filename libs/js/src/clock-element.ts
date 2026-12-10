/**
 * `<emt-clock>`: a ticking Earth Metric Time display. Framework-free custom element.
 *
 *     import "earthmetrictime/clock-element";             // with a bundler, or
 *     <script src="emt.min.js"></script>                   // the single-file build defines it too
 *     <emt-clock></emt-clock>                              2026@346.534
 *     <emt-clock form="time" precision="5"></emt-clock>    534.12emt
 *     <emt-clock form="clock"></emt-clock>                 .534
 *
 * Attributes:
 *   form       stamp (default) | date | time | clock | short | mjd | restricted
 *   precision  digits after the point; default 3 (for form="time": total digits, minimum 3)
 *   at         optional fixed instant (a stamp or ISO 8601 text) to show instead of now
 *
 * Its accessible name (`aria-label`) is the spoken form, "five thirty-four E M T", updated
 * once per milliday. The element sleeps exactly until its text next changes, and stops entirely while the page
 * is hidden or the element is detached. Importing this module registers the element when
 * `customElements` exists; in Node it is inert.
 */
import { floorDiv, parse, parseIso } from "./core.js";
import * as fast from "./ms.js";

export const CLOCK_FORMS = ["stamp", "date", "time", "clock", "short", "mjd", "restricted"] as const;
export type ClockForm = (typeof CLOCK_FORMS)[number];

/** The text an `<emt-clock>` shows for a millisecond instant. Pure; usable for server rendering. */
export function renderClock(ms: number, form: ClockForm = "stamp", precision = 3): string {
  switch (form) {
    case "date": return fast.date(ms);
    case "time": return fast.time(ms, Math.max(3, precision));
    case "clock": return fast.clock(ms, Math.max(1, precision));
    case "short": return fast.short(ms, precision);
    case "mjd": return fast.mjd(ms, precision);
    case "restricted": return fast.restricted(ms, precision);
    default: return fast.stamp(ms, precision);
  }
}

/**
 * What a screen reader should say for an `<emt-clock>`: the spoken form of SPEC section 3
 * ("five thirty-four E M T"), preceded by the date where the form shows one. It changes once
 * per milliday (86.4 s) whatever the visual precision.
 */
export function clockLabel(ms: number, form: ClockForm = "stamp"): string {
  if (form === "mjd") return "M J D " + fast.mjd(ms, 3).slice(3);
  const f = fast.fields(ms);
  const day = `${f.weekYear} day ${f.day}`;
  if (form === "date") return day;
  const said = fast.spoken(ms);
  if (form === "time" || form === "clock") return said;
  return form === "short" ? `day ${f.day}, ${said}` : `${day}, ${said}`;
}

/** Milliseconds until the rendered text next changes. */
export function nextTickDelay(ms: number, form: ClockForm = "stamp", precision = 3): number {
  if (form === "date") return fast.untilNextTick(ms, 0);
  if (form === "time") return fast.untilNextTick(ms, Math.max(3, precision));
  if (form === "clock") return fast.untilNextTick(ms, Math.max(1, precision));
  return fast.untilNextTick(ms, precision);
}

function readPrecision(value: string | null): number {
  if (value === null || !/^[0-9]{1,2}$/.test(value)) return 3;
  return Math.min(Number(value), 18);
}

function readForm(value: string | null): ClockForm {
  return (CLOCK_FORMS as readonly string[]).includes(value ?? "") ? (value as ClockForm) : "stamp";
}

type Timer = ReturnType<typeof setTimeout>;
const Base: typeof HTMLElement =
  typeof HTMLElement === "undefined" ? (class {} as unknown as typeof HTMLElement) : HTMLElement;

export class EmtClockElement extends Base {
  static readonly observedAttributes = ["form", "precision", "at"];

  #timer: Timer | undefined;
  #onVisibility = (): void => this.#restart();

  /** stamp | date | time | clock | short | mjd | restricted */
  get form(): ClockForm {
    return readForm(this.getAttribute("form"));
  }

  set form(value: ClockForm) {
    this.setAttribute("form", value);
  }

  get precision(): number {
    return readPrecision(this.getAttribute("precision"));
  }

  set precision(value: number) {
    this.setAttribute("precision", String(value));
  }

  /** True while a tick is scheduled (false when hidden, detached or showing a fixed instant). */
  get running(): boolean {
    return this.#timer !== undefined;
  }

  connectedCallback(): void {
    if (!this.hasAttribute("role")) this.setAttribute("role", "timer");
    if (!this.hasAttribute("translate")) this.setAttribute("translate", "no");
    this.ownerDocument.addEventListener("visibilitychange", this.#onVisibility);
    this.#restart();
  }

  disconnectedCallback(): void {
    this.ownerDocument.removeEventListener("visibilitychange", this.#onVisibility);
    this.#stop();
  }

  attributeChangedCallback(): void {
    if (this.isConnected) this.#restart();
  }

  #fixed(): number | undefined {
    const at = this.getAttribute("at");
    if (at === null) return undefined;
    try {
      let ns: bigint;
      try { ns = parse(at); } catch { ns = parseIso(at); }
      const ms = Number(floorDiv(ns, 1_000_000n));
      return Math.abs(ms) <= 8.64e15 ? ms : undefined; // beyond Date's range: fall back to now
    } catch {
      return undefined;
    }
  }

  #stop(): void {
    if (this.#timer !== undefined) clearTimeout(this.#timer);
    this.#timer = undefined;
  }

  #restart(): void {
    this.#stop();
    const fixed = this.#fixed();
    if (fixed !== undefined) {
      this.#show(fixed);
      return;
    }
    if (this.ownerDocument.hidden) return; // paused; resumes on visibilitychange
    this.#tick();
  }

  #show(ms: number): void {
    const text = renderClock(ms, this.form, this.precision);
    if (this.textContent !== text) this.textContent = text;
    const label = clockLabel(ms, this.form);
    if (this.getAttribute("aria-label") !== label) this.setAttribute("aria-label", label);
  }

  #tick(): void {
    this.#timer = undefined;
    const now = Date.now();
    this.#show(now);
    // A timer, never requestAnimationFrame alone: frames stop in occluded or headless pages
    // whose `document.hidden` is still false, and the clock would stall. Precisions that change
    // faster than the screen refreshes are simply redrawn once per frame interval.
    const delay = Math.max(nextTickDelay(now, this.form, this.precision), 16);
    this.#timer = setTimeout(() => this.#tick(), delay);
  }
}

/** Registers `<emt-clock>` (or another tag name). Safe to call twice and outside a browser. */
export function defineEmtClock(tagName = "emt-clock"): void {
  // `customElements` is undefined in Node and null in an extension's content-script world
  if (typeof customElements === "undefined" || !customElements || customElements.get(tagName)) return;
  customElements.define(tagName, EmtClockElement);
}

defineEmtClock();

declare global {
  interface HTMLElementTagNameMap {
    "emt-clock": EmtClockElement;
  }
}
