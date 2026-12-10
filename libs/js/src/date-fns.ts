/**
 * date-fns adapter: functions in the date-fns style, taking a `Date` or a millisecond number.
 *
 *     import { formatEMT, parseEMT, getEMTWeekYear } from "earthmetrictime/date-fns";
 *     formatEMT(new Date(), 3);            // '2026@346.534'
 *     parseEMT("2026@346.534");            // Date 2026-12-10T12:48:57.600Z
 *
 * `getEMTWeekYear` equals date-fns `getISOWeekYear` evaluated in UTC; EMT never uses the
 * local time zone.
 */
import { isValid, toDate } from "date-fns";
import { EMT } from "./emt.js";
import * as fast from "./ms.js";
import type { MsFields } from "./ms.js";

export type DateArg = Date | number;

function msOf(date: DateArg): number {
  const d = toDate(date);
  if (!isValid(d)) throw new RangeError("Invalid time value");
  return d.getTime();
}

/** The stamp, `'2026@346.53412'`. Precision 0 gives the date alone. */
export function formatEMT(date: DateArg, precision = 5): string {
  return fast.stamp(msOf(date), precision);
}

/** `'2026@346'`. */
export function formatEMTDate(date: DateArg): string {
  return fast.date(msOf(date));
}

/** `'534emt'`. */
export function formatEMTTime(date: DateArg, precision = 3): string {
  return fast.time(msOf(date), precision);
}

/** Strictly parse a stamp, restricted form or day count to a `Date` (earliest millisecond named). */
export function parseEMT(text: string): Date {
  return new Date(fast.parse(text));
}

/** The ISO week-numbering year in UTC. NOT `date.getFullYear()`. */
export function getEMTWeekYear(date: DateArg): number {
  return fast.fields(msOf(date)).weekYear;
}

/** Day of the week-year, from 0. */
export function getEMTDay(date: DateArg): number {
  return fast.fields(msOf(date)).day;
}

/** All fields. */
export function getEMTFields(date: DateArg): MsFields {
  return fast.fields(msOf(date));
}

/** A `Date` or millisecond number -> EMT. */
export function toEMT(date: DateArg): EMT {
  return EMT.fromUnixMs(msOf(date));
}

/** EMT -> `Date`, floored to the millisecond. */
export function fromEMT(t: EMT): Date {
  return t.toDate();
}
