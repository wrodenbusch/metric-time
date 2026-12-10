/**
 * Svelte store (works with Svelte 3, 4 and 5; this module imports nothing from Svelte, it
 * simply implements the store contract).
 *
 *     <script>
 *       import { emtClock } from "earthmetrictime/svelte";
 *       const clock = emtClock({ form: "time" });
 *     </script>
 *     <time role="timer" aria-label={$clock?.label}>{$clock?.text ?? "…"}</time>
 *
 * The store value is `{ text, label, ms }`, or `null` on the server (no `window`), where the
 * time in the browser cannot be known. The timer runs only while there are subscribers and
 * never while the page is hidden.
 */
import { fixedMs, readClock, resolveClockOptions, startTicker } from "./ticker.js";
import type { ClockForm, ClockOptions, ClockReading } from "./ticker.js";

export type { ClockForm, ClockOptions, ClockReading };

export interface EmtClockStore {
  /** The Svelte store contract: calls `run` now and on every change; returns unsubscribe. */
  subscribe(run: (value: ClockReading | null) => void): () => void;
}

export interface EmtClockStoreOptions extends ClockOptions {
  /** Show this fixed instant instead of now. */
  at?: Date | number | { unixNs: bigint };
}

export function emtClock(options: EmtClockStoreOptions = {}): EmtClockStore {
  const { form, precision } = resolveClockOptions(options);
  const at = options.at === undefined ? undefined : fixedMs(options.at);
  const subscribers = new Set<(value: ClockReading | null) => void>();
  let stop: (() => void) | undefined;
  let current: ClockReading | null = at === undefined ? null : readClock(at, form, precision);

  const live = at === undefined && typeof window !== "undefined";
  const update = (): void => {
    const next = readClock(Date.now(), form, precision);
    if (current && current.text === next.text && current.label === next.label) return;
    current = next;
    for (const run of [...subscribers]) run(current);
  };

  return {
    subscribe(run) {
      subscribers.add(run);
      if (live && subscribers.size === 1) {
        current = readClock(Date.now(), form, precision);
        stop = startTicker(update, form, precision);
      } else if (live) {
        update();
      }
      run(current);
      return () => {
        subscribers.delete(run);
        if (subscribers.size === 0) {
          stop?.();
          stop = undefined;
        }
      };
    },
  };
}
