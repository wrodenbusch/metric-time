/**
 * Entry point of the single-file browser build, `dist/emt.min.js`.
 *
 *     <script src="emt.min.js"></script>
 *     <emt-clock></emt-clock>
 *     <script>
 *       EMT.now().stamp(3);                 // the global IS the EMT class
 *       EMT.ms.stamp(Date.now(), 3);        // fast path
 *       EMT.parse("2026@346.534").toDate();
 *       EMT.Duration, EMT.isStamp, EMT.formatDuration, EMT.EmtClockElement ...
 *       EMT.api.parse("2026@346.534");      // the functional API (bigint nanoseconds)
 *     </script>
 */
import * as api from "./index.js";
import { CLOCK_FORMS, EmtClockElement, clockLabel, defineEmtClock, nextTickDelay, renderClock } from "./clock-element.js";

const { EMT: EMTClass, ...rest } = api;
const extras = { ...rest, CLOCK_FORMS, EmtClockElement, clockLabel, defineEmtClock, nextTickDelay, renderClock };
for (const [key, value] of Object.entries(extras)) {
  // never shadow a static of the class: EMT.parse() returns an EMT, the function parse() a bigint
  if (!Object.prototype.hasOwnProperty.call(EMTClass, key)) {
    Object.defineProperty(EMTClass, key, { value, enumerable: true });
  }
}
/** The complete module namespace, for the functional API: `EMT.api.parse("...")` is a bigint. */
Object.defineProperty(EMTClass, "api", { value: api, enumerable: true });

export type BrowserGlobal = typeof api.EMT & Omit<typeof api, "EMT" | "parse" | "parseUrl"> & {
  api: typeof api;
  CLOCK_FORMS: typeof CLOCK_FORMS;
  EmtClockElement: typeof EmtClockElement;
  clockLabel: typeof clockLabel;
  defineEmtClock: typeof defineEmtClock;
  nextTickDelay: typeof nextTickDelay;
  renderClock: typeof renderClock;
};

export default EMTClass as BrowserGlobal;
