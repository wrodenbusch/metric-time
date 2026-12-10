/**
 * Moment plugin. Moment has no plugin registry, so call the installer once:
 *
 *     import moment from "moment";
 *     import installEMT from "earthmetrictime/moment";
 *     installEMT(moment);
 *     moment().emtStamp(3);                 // '2026@346.534'
 *     moment.emt("2026@346.534").toISOString();
 *
 * Everything goes through the instant; the moment's zone or UTC mode makes no difference.
 * `emtWeekYear()` equals `moment.utc(m).isoWeekYear()`, which is not `m.year()`.
 */
import type momentNs from "moment";
import { EMT } from "./emt.js";
import * as fast from "./ms.js";

declare module "moment" {
  interface Moment {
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
  /** Strictly parse EMT text (or take an EMT value) into a UTC moment. */
  function emt(input: string | EMT): momentNs.Moment;
}

function msOf(m: momentNs.Moment): number {
  const ms = m.valueOf();
  if (!m.isValid() || !Number.isFinite(ms)) throw new RangeError("Invalid moment");
  return ms;
}

/** Adds the `emt*` methods to `moment.fn` and `moment.emt()`. Returns the same `moment`. */
export function installEMT<M extends typeof momentNs>(moment: M): M {
  const fn = moment.fn as momentNs.Moment;
  fn.emt = function (this: momentNs.Moment) { return EMT.fromUnixMs(msOf(this)); };
  fn.emtStamp = function (this: momentNs.Moment, precision = 5) { return fast.stamp(msOf(this), precision); };
  fn.emtDate = function (this: momentNs.Moment) { return fast.date(msOf(this)); };
  fn.emtTime = function (this: momentNs.Moment, precision = 3) { return fast.time(msOf(this), precision); };
  fn.emtWeekYear = function (this: momentNs.Moment) { return fast.fields(msOf(this)).weekYear; };
  fn.emtDay = function (this: momentNs.Moment) { return fast.fields(msOf(this)).day; };
  (moment as unknown as { emt: (i: string | EMT) => momentNs.Moment }).emt = (input) =>
    moment.utc(EMT.isEMT(input) ? input.toDate().getTime() : fast.parse(input));
  return moment;
}

export default installEMT;
