/**
 * Vue 3 composable.
 *
 *     <script setup>
 *     import { useEmt } from "earthmetrictime/vue";
 *     const { text, label } = useEmt({ form: "time" });      // refs
 *     </script>
 *     <template><time role="timer" :aria-label="label">{{ text ?? "…" }}</time></template>
 *
 * `form`, `precision` and `at` may be plain values, refs or getters; the clock follows them.
 *
 * Server rendering and hydration: the refs are `null` during server rendering and during the
 * client's hydrating render, and are filled in `onMounted`, which runs after hydration. Server
 * and client therefore render the same markup first and there is no hydration mismatch. With a
 * fixed `at` the refs have their values immediately, on the server too.
 */
import { getCurrentInstance, onMounted, onUnmounted, shallowRef, toValue, watch } from "vue";
import type { MaybeRefOrGetter, ShallowRef } from "vue";
import { fixedMs, readClock, resolveClockOptions, startTicker } from "./ticker.js";
import type { ClockForm, ClockReading } from "./ticker.js";

export type { ClockForm, ClockReading };

export interface UseEmtOptions {
  form?: MaybeRefOrGetter<ClockForm | undefined>;
  precision?: MaybeRefOrGetter<number | undefined>;
  /** Show this fixed instant instead of now. */
  at?: MaybeRefOrGetter<Date | number | { unixNs: bigint } | undefined>;
}

export interface UseEmtReturn {
  /** The text to show, or `null` before mount (and on the server) for a live clock. */
  text: Readonly<ShallowRef<string | null>>;
  /** The spoken form for `aria-label`, or `null` before mount. */
  label: Readonly<ShallowRef<string | null>>;
  /** The millisecond instant of the reading, or `null` before mount. */
  ms: Readonly<ShallowRef<number | null>>;
  /** Stops the clock early (it stops by itself when the component unmounts). */
  stop: () => void;
}

export function useEmt(options: UseEmtOptions = {}): UseEmtReturn {
  const text = shallowRef<string | null>(null);
  const label = shallowRef<string | null>(null);
  const ms = shallowRef<number | null>(null);
  let stopTicker: (() => void) | undefined;
  let mounted = false;

  const settings = (): { form: ClockForm; precision: number; at: number | undefined } => {
    const at = toValue(options.at);
    return {
      ...resolveClockOptions({ form: toValue(options.form), precision: toValue(options.precision) }),
      at: at === undefined ? undefined : fixedMs(at),
    };
  };
  const show = (reading: ClockReading): void => {
    text.value = reading.text;
    label.value = reading.label;
    ms.value = reading.ms;
  };
  const restart = (): void => {
    stopTicker?.();
    stopTicker = undefined;
    const { form, precision, at } = settings();
    if (at !== undefined) {
      show(readClock(at, form, precision)); // deterministic: fine on the server
      return;
    }
    if (!mounted) {
      text.value = label.value = ms.value = null; // the server and the hydrating render agree
      return;
    }
    const update = (): void => show(readClock(Date.now(), form, precision));
    update();
    stopTicker = startTicker(update, form, precision);
  };
  const stop = (): void => {
    stopTicker?.();
    stopTicker = undefined;
  };

  restart();
  watch(() => { const s = settings(); return [s.form, s.precision, s.at] as const; }, restart);
  if (getCurrentInstance()) {
    onMounted(() => { mounted = true; restart(); });
    onUnmounted(stop);
  } else if (typeof window !== "undefined") {
    mounted = true; // used outside a component, in the browser: start now; the caller stops it
    restart();
  }
  return { text, label, ms, stop };
}
