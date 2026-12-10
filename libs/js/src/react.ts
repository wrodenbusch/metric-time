/**
 * React bindings (React 18+).
 *
 *     import { useEmt, EmtClock } from "earthmetrictime/react";
 *
 *     function Header() {
 *       const { text } = useEmt({ form: "time" });        // '534emt', re-renders when it changes
 *       return <span>{text ?? "…"}</span>;
 *     }
 *     <EmtClock />                                         // <time role="timer">2026@346.534</time>
 *     <EmtClock form="time" precision={5} className="clock" />
 *     <EmtClock at={order.createdAt} />                    // a fixed instant: renders on the server too
 *
 * Server rendering and hydration. The server cannot know what time it will be in the browser,
 * so a live clock renders a placeholder on the server (`text` is `null`; `<EmtClock>` shows its
 * `fallback`) and the SAME placeholder on the client's first, hydrating render. Only after
 * hydration does it switch to the live time. This is `useSyncExternalStore` with a server
 * snapshot, so there is no hydration mismatch and no `suppressHydrationWarning`. A clock given
 * `at` is deterministic and renders its text on the server.
 *
 * Re-renders happen exactly when the text changes (every 86.4 s at the default precision),
 * never while the tab is hidden.
 */
import { createElement, useCallback, useMemo, useRef, useSyncExternalStore } from "react";
import type { ComponentPropsWithoutRef, ReactElement } from "react";
import { fixedMs, readClock, resolveClockOptions, startTicker } from "./ticker.js";
import type { ClockForm, ClockOptions, ClockReading } from "./ticker.js";

export type { ClockForm, ClockOptions, ClockReading };

export interface UseEmtOptions extends ClockOptions {
  /** Show this fixed instant instead of now (a Date, integer milliseconds, or an EMT). */
  at?: Date | number | { unixNs: bigint };
}

/** What `useEmt` returns. Every field is `null` on the server and during hydration (live clocks). */
export interface EmtReading {
  text: string | null;
  label: string | null;
  ms: number | null;
}

const PENDING: EmtReading = Object.freeze({ text: null, label: null, ms: null });

/** The current Earth Metric Time, kept up to date. See the module comment for SSR behaviour. */
export function useEmt(options: UseEmtOptions = {}): EmtReading {
  const { form, precision } = resolveClockOptions(options);
  const at = options.at === undefined ? undefined : fixedMs(options.at);
  const last = useRef<ClockReading | undefined>(undefined);

  const subscribe = useCallback(
    (onChange: () => void) => (at === undefined ? startTicker(onChange, form, precision) : () => {}),
    [at, form, precision],
  );
  const getSnapshot = useCallback((): EmtReading => {
    const now = at ?? Date.now();
    const reading = readClock(now, form, precision);
    // keep the same object while the text is unchanged: React compares snapshots by identity
    if (!last.current || last.current.text !== reading.text || last.current.label !== reading.label) {
      last.current = reading;
    }
    return last.current;
  }, [at, form, precision]);
  const fixed = useMemo(() => (at === undefined ? PENDING : readClock(at, form, precision)), [at, form, precision]);
  const getServerSnapshot = useCallback((): EmtReading => fixed, [fixed]);

  return useSyncExternalStore(subscribe, getSnapshot, getServerSnapshot);
}

export interface EmtClockProps extends Omit<ComponentPropsWithoutRef<"time">, "children">, UseEmtOptions {
  /** Shown on the server and until hydration completes (live clocks only). Default: a blank of the same shape. */
  fallback?: string;
}

/** A figure space is as wide as a digit, so the placeholder holds the clock's final width. */
const FS = "\u2007";
const blank = (n: number): string => FS.repeat(n);
const tail = (p: number): string => (p ? "." + blank(p) : "");
const BLANKS: Record<ClockForm, (p: number) => string> = {
  stamp: (p) => `${blank(4)}@${blank(3)}${tail(p)}`,
  restricted: (p) => `${blank(4)}emt${blank(3)}${tail(p)}`,
  date: () => `${blank(4)}@${blank(3)}`,
  short: (p) => `@${blank(3)}${tail(p)}`,
  time: (p) => `${blank(3)}${tail(Math.max(p, 3) - 3)}emt`,
  clock: (p) => "." + blank(Math.max(p, 1)),
  mjd: (p) => `mjd${blank(5)}${tail(p)}`,
};

/**
 * A ticking `<time role="timer">` element. Extra props (className, style, id, data-*) go to
 * the element. The accessible name is the spoken form ("five thirty-four E M T").
 */
export function EmtClock(props: EmtClockProps): ReactElement {
  const { form: formProp, precision: precisionProp, at, fallback, ...rest } = props;
  const { form, precision } = resolveClockOptions({ form: formProp, precision: precisionProp });
  const reading = useEmt({ form, precision, at });
  const fixedIso = at === undefined || reading.ms === null ? undefined : new Date(reading.ms).toISOString();
  return createElement(
    "time",
    {
      role: "timer",
      translate: "no",
      "aria-label": reading.label ?? undefined,
      dateTime: fixedIso,
      ...rest,
    },
    reading.text ?? fallback ?? BLANKS[form](precision),
  );
}
