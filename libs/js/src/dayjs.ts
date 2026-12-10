/**
 * Day.js plugin.
 *
 *     import dayjs from "dayjs";
 *     import emtPlugin from "earthmetrictime/dayjs";
 *     dayjs.extend(emtPlugin);
 *     dayjs().emtStamp(3);                  // '2026@346.534'
 *     dayjs.emt("2026@346.534").toISOString();
 *
 * Everything goes through the instant, so the Day.js object's time zone or UTC mode makes no
 * difference. `dayjs.emt()` returns a UTC-mode object when the `utc` plugin is loaded.
 */
import type { Dayjs, PluginFunc } from "dayjs";
import { EMT } from "./emt.js";
import * as fast from "./ms.js";

declare module "dayjs" {
  interface Dayjs {
    /** This instant as an EMT value. */
    emt(): EMT;
    /** `'2026@346.53412'`. */
    emtStamp(precision?: number): string;
    /** `'2026@346'`. */
    emtDate(): string;
    /** `'534emt'`. */
    emtTime(precision?: number): string;
    /** The ISO week-numbering year in UTC. NOT `.year()`. */
    emtWeekYear(): number;
    /** Day of the week-year, from 0. */
    emtDay(): number;
  }
  /** Strictly parse EMT text (or take an EMT value) into a Day.js object. */
  function emt(input: string | EMT): import("dayjs").Dayjs;
}

function msOf(d: Dayjs): number {
  const ms = d.valueOf();
  if (!Number.isFinite(ms)) throw new RangeError("Invalid Day.js date");
  return ms;
}

export const emtPlugin: PluginFunc = (_option, dayjsClass, dayjsFactory) => {
  const proto = dayjsClass.prototype as Dayjs;
  proto.emt = function (this: Dayjs) { return EMT.fromUnixMs(msOf(this)); };
  proto.emtStamp = function (this: Dayjs, precision = 5) { return fast.stamp(msOf(this), precision); };
  proto.emtDate = function (this: Dayjs) { return fast.date(msOf(this)); };
  proto.emtTime = function (this: Dayjs, precision = 3) { return fast.time(msOf(this), precision); };
  proto.emtWeekYear = function (this: Dayjs) { return fast.fields(msOf(this)).weekYear; };
  proto.emtDay = function (this: Dayjs) { return fast.fields(msOf(this)).day; };
  const factory = dayjsFactory as typeof dayjsFactory & { utc?: (ms: number) => Dayjs; emt: (i: string | EMT) => Dayjs };
  factory.emt = (input: string | EMT): Dayjs => {
    const ms = EMT.isEMT(input) ? input.toDate().getTime() : fast.parse(input);
    return typeof factory.utc === "function" ? factory.utc(ms) : dayjsFactory(ms);
  };
};

export default emtPlugin;
