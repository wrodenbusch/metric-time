/**
 * The shared scheduler behind the framework bindings: call back exactly when the displayed
 * text next changes, and not at all while the page is hidden. No framework, no DOM required.
 */
import { clockLabel, nextTickDelay, renderClock } from "./clock-element.js";
import type { ClockForm } from "./clock-element.js";

export type { ClockForm };

export interface ClockReading {
  /** The text to show, e.g. `'2026@346.534'`. */
  readonly text: string;
  /** What a screen reader should say: `'2026 day 346, five thirty-four E M T'`. */
  readonly label: string;
  /** The millisecond instant this reading was taken at. */
  readonly ms: number;
}

export interface ClockOptions {
  /** stamp (default) | date | time | clock | short | mjd | restricted */
  form?: ClockForm;
  /** Digits after the point (for `time`: total digits, at least 3). Default 3. */
  precision?: number;
}

export function readClock(ms: number, form: ClockForm = "stamp", precision = 3): ClockReading {
  return { text: renderClock(ms, form, precision), label: clockLabel(ms, form), ms };
}

interface Doc {
  hidden: boolean;
  addEventListener(type: string, listener: () => void): void;
  removeEventListener(type: string, listener: () => void): void;
}

/**
 * Calls `onTick` each time the text for (form, precision) changes. Returns a stop function.
 * Sleeps exactly until the next change (at least 16 ms), pauses while `document.hidden`, and
 * calls `onTick` once on becoming visible again.
 */
export function startTicker(onTick: () => void, form: ClockForm = "stamp", precision = 3): () => void {
  const doc = (globalThis as { document?: Doc }).document;
  let timer: ReturnType<typeof setTimeout> | undefined;
  let stopped = false;
  const schedule = (): void => {
    if (stopped || doc?.hidden) return;
    timer = setTimeout(() => {
      timer = undefined;
      onTick();
      schedule();
    }, Math.max(nextTickDelay(Date.now(), form, precision), 16));
  };
  const onVisibility = (): void => {
    if (timer !== undefined) clearTimeout(timer);
    timer = undefined;
    if (!doc?.hidden && !stopped) {
      onTick();
      schedule();
    }
  };
  doc?.addEventListener("visibilitychange", onVisibility);
  schedule();
  return () => {
    stopped = true;
    if (timer !== undefined) clearTimeout(timer);
    timer = undefined;
    doc?.removeEventListener("visibilitychange", onVisibility);
  };
}

/** Normalises user options the same way everywhere. */
export function resolveClockOptions(options: ClockOptions | undefined): { form: ClockForm; precision: number } {
  const precision = options?.precision ?? 3;
  return {
    form: options?.form ?? "stamp",
    precision: Number.isInteger(precision) && precision >= 0 && precision <= 18 ? precision : 3,
  };
}

/** Milliseconds of a fixed instant given as a Date, a millisecond number or EMT-like value. */
export function fixedMs(at: Date | number | { unixNs: bigint }): number {
  if (typeof at === "number") return at;
  if (typeof (at as { unixNs?: unknown }).unixNs === "bigint") {
    const ns = (at as { unixNs: bigint }).unixNs;
    return Number((ns - (((ns % 1_000_000n) + 1_000_000n) % 1_000_000n)) / 1_000_000n);
  }
  return (at as Date).getTime();
}
