// Content script: adds the Earth Metric Time stamp to the tooltip of <time datetime="..."> elements.
//
// It reads exactly one thing from a page: the `datetime` attribute of <time> elements, and only
// acts when that attribute is a complete instant (a date, a time and "Z" or a UTC offset). It
// never looks at page text, sends nothing anywhere, and changes only the `title` attribute (plus
// `data-emt*` bookkeeping attributes). It is injected only after the user asks: once, from the
// popup, or always, after granting the optional permission.
//
// Built from the library's sources (libs/js/src), so the arithmetic is the tested one.
import { parseIso } from "../../../libs/js/src/core.js";
import { stamp } from "../../../libs/js/src/ms.js";

const PRECISION = 3;
const HAS_ZONE = /^[0-9+-][0-9-]*[Tt ][0-9:.,]+(Z|z|[+-][0-9]{2}:?[0-9]{2})$/;

interface State {
  scan(): number;
}
const KEY = "__emtAnnotate";
const world = globalThis as unknown as Record<string, State | undefined>;

/** Milliseconds of a `datetime` attribute that names an instant; undefined for anything else. */
export function instantOf(value: string): number | undefined {
  const text = value.trim();
  if (!HAS_ZONE.test(text)) return undefined; // dates, local times, durations, weeks: not instants
  try {
    const ns = parseIso(text);
    const ms = Number((ns - (((ns % 1_000_000n) + 1_000_000n) % 1_000_000n)) / 1_000_000n);
    return Math.abs(ms) <= 8.64e15 ? ms : undefined;
  } catch {
    return undefined;
  }
}

function clear(el: Element): void {
  if (!el.hasAttribute("data-emt")) return;
  const own = el.getAttribute("data-emt-title") ?? "";
  if (own) el.setAttribute("title", own);
  else el.removeAttribute("title");
  for (const name of ["data-emt", "data-emt-src", "data-emt-title"]) el.removeAttribute(name);
}

function annotate(el: Element): boolean {
  const source = el.getAttribute("datetime");
  if (source === null) {
    clear(el);
    return false;
  }
  if (el.getAttribute("data-emt-src") === source) return true; // already done for this value
  const ms = instantOf(source);
  if (ms === undefined) {
    clear(el);
    return false;
  }
  const text = stamp(ms, PRECISION);
  const own = el.hasAttribute("data-emt") ? el.getAttribute("data-emt-title") ?? "" : el.getAttribute("title") ?? "";
  el.setAttribute("data-emt-title", own);
  el.setAttribute("data-emt-src", source);
  el.setAttribute("data-emt", text);
  el.setAttribute("title", own ? `${own} · ${text}` : text);
  return true;
}

function install(): State {
  const scan = (root: ParentNode = document): number => {
    let n = 0;
    for (const el of root.querySelectorAll("time[datetime]")) if (annotate(el)) n++;
    return n;
  };
  let pending = false;
  const queue = new Set<Node>();
  const flush = (): void => {
    pending = false;
    for (const node of queue) {
      if (!(node instanceof Element) || !node.isConnected) continue;
      if (node.localName === "time") annotate(node);
      scan(node);
    }
    queue.clear();
  };
  new MutationObserver((records) => {
    for (const r of records) {
      if (r.type === "attributes") queue.add(r.target);
      else for (const node of r.addedNodes) if (node.nodeType === 1) queue.add(node);
    }
    if (queue.size && !pending) {
      pending = true;
      setTimeout(flush, 100);
    }
  }).observe(document.documentElement, {
    subtree: true, childList: true, attributes: true, attributeFilter: ["datetime"],
  });
  return { scan: () => scan(document) };
}

const state = (world[KEY] ??= install());
// the value of the last expression is what scripting.executeScript() returns to the popup
const annotated = state.scan();
export default annotated;
