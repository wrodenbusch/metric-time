/**
 * The fast millisecond path: everything `Date` can express, with plain `number` arithmetic.
 *
 * `ms` is an integer count of milliseconds since the Unix epoch, as returned by `Date.now()`
 * and `date.getTime()`. All intermediate values are integers below 2**53, so this path is
 * exact; it agrees with the bigint core (and with the test vectors) at millisecond resolution.
 * No allocation of bigints, no `Intl`, no time zones.
 *
 *     import { ms } from "earthmetrictime";
 *     ms.stamp(Date.now(), 3)      // '2026@346.534'
 */
import {
  MJD_UNIX_EPOCH, MS_PER_DAY, NS_PER_DAY, calendarOfUnixDay, checkPrecision, formatWeekYear,
  parseTicks, spoken as spokenMillidays,
} from "./core.js";
import type { CalendarFields } from "./core.js";

/** The fields of a millisecond instant. */
export interface MsFields extends CalendarFields {
  /** Milliseconds since 00:00 UTC, 0 to 86 399 999. */
  readonly msOfDay: number;
}

const MAX_DATE_MS = 8.64e15;

function check(msValue: number): number {
  if (typeof msValue !== "number" || !Number.isInteger(msValue) || Math.abs(msValue) > MAX_DATE_MS) {
    throw new RangeError(`not an integer millisecond timestamp in Date's range: ${String(msValue)}`);
  }
  return msValue;
}

/** Accepts a millisecond count or a `Date`. */
export type MsInput = number | Date;

function toMs(input: MsInput): number {
  return check(typeof input === "number" ? input : typeof input?.getTime === "function" ? input.getTime() : NaN);
}

// A one-entry cache: consecutive calls almost always fall on the same day (a ticking clock,
// a log stream), and the calendar of a day never changes.
let cachedDay = NaN;
let cachedCalendar: CalendarFields | undefined;
let cachedYearText = "";
let cachedDayText = "";

function calendar(unixDay: number): CalendarFields {
  if (unixDay !== cachedDay || cachedCalendar === undefined) {
    cachedCalendar = calendarOfUnixDay(unixDay);
    cachedDay = unixDay;
    cachedYearText = formatWeekYear(cachedCalendar.weekYear);
    cachedDayText = pad3(cachedCalendar.day);
  }
  return cachedCalendar;
}

const pad3 = (n: number): string => (n < 10 ? "00" + n : n < 100 ? "0" + n : "" + n);

/** floor(msOfDay * 10**precision / 86_400_000) as a zero-padded string. */
function frac(msOfDay: number, precision: number): string {
  if (precision <= 8) {
    // msOfDay * 1e8 < 8.64e15 < 2**53: exact
    return String(Math.floor((msOfDay * 10 ** precision) / MS_PER_DAY)).padStart(precision, "0");
  }
  return ((BigInt(msOfDay) * 1_000_000n * 10n ** BigInt(precision)) / NS_PER_DAY)
    .toString().padStart(precision, "0");
}

/** Every field of a millisecond instant. */
export function fields(input: MsInput): MsFields {
  const t = toMs(input);
  const unixDay = Math.floor(t / MS_PER_DAY);
  return { ...calendar(unixDay), msOfDay: t - unixDay * MS_PER_DAY };
}

function stampWith(input: MsInput, precision: number, sep: string): string {
  checkPrecision(precision);
  const t = toMs(input);
  const unixDay = Math.floor(t / MS_PER_DAY);
  calendar(unixDay);
  const s = cachedYearText + sep + cachedDayText;
  return precision ? s + "." + frac(t - unixDay * MS_PER_DAY, precision) : s;
}

/** `'2026@346.53412'`. Precision 0 gives the date alone. */
export function stamp(input: MsInput, precision = 5): string {
  return stampWith(input, precision, "@");
}

/** `'2026@346'`. */
export function date(input: MsInput): string {
  return stampWith(input, 0, "@");
}

/** `'2026emt346.53412'`: where `@` is not allowed. */
export function restricted(input: MsInput, precision = 5): string {
  return stampWith(input, precision, "emt");
}

/** `'2026%40346.53412'`: inside a URL path or query. */
export function url(input: MsInput, precision = 5): string {
  return stampWith(input, precision, "%40");
}

/** `'@346.534'`: display only. */
export function short(input: MsInput, precision = 3): string {
  checkPrecision(precision);
  const t = toMs(input);
  const unixDay = Math.floor(t / MS_PER_DAY);
  calendar(unixDay);
  const s = "@" + cachedDayText;
  return precision ? s + "." + frac(t - unixDay * MS_PER_DAY, precision) : s;
}

function msOfDay(input: MsInput): number {
  const t = toMs(input);
  return t - Math.floor(t / MS_PER_DAY) * MS_PER_DAY;
}

/** `'534emt'` / `'534.12emt'`. precision >= 3. */
export function time(input: MsInput, precision = 3): string {
  if (Number.isInteger(precision) && precision < 3) {
    throw new RangeError("a time alone has at least three digits");
  }
  checkPrecision(precision, 3);
  const d = frac(msOfDay(input), precision);
  return d.slice(0, 3) + (precision > 3 ? "." + d.slice(3) : "") + "emt";
}

/** The time of day as it is said in English: `'five thirty-four E M T'`. */
export function spoken(input: MsInput): string {
  return spokenMillidays(Math.floor(msOfDay(input) / 86_400));
}

/** `'.534'`: clock faces only. */
export function clock(input: MsInput, precision = 3): string {
  checkPrecision(precision, 1);
  return "." + frac(msOfDay(input), precision);
}

/** `'mjd61384.53412'`, truncated toward minus infinity. */
export function mjd(input: MsInput, precision = 5): string {
  checkPrecision(precision);
  const t = toMs(input);
  const unixDay = Math.floor(t / MS_PER_DAY);
  const day = unixDay + MJD_UNIX_EPOCH;
  if (precision === 0) return "mjd" + day;
  const f = frac(t - unixDay * MS_PER_DAY, precision);
  if (day >= 0) return `mjd${day}.${f}`;
  // a negative real number truncated toward minus infinity borrows from the whole part
  if (/^0+$/.test(f)) return `mjd-${-day}.${f}`;
  const borrowed = (10n ** BigInt(precision) - BigInt(f)).toString().padStart(precision, "0");
  return `mjd-${-day - 1}.${borrowed}`;
}

/**
 * Strictly parse a stamp, restricted form or day count to integer milliseconds: the earliest
 * millisecond inside the named interval (so `ms.parse(ms.stamp(t, 8)) === t`; eight digits
 * are finer than a millisecond). Throws if outside `Date`'s range.
 */
export function parse(s: string): number {
  const value = parseTicks(s, 86_400_000n);
  if (value > BigInt(MAX_DATE_MS) || value < -BigInt(MAX_DATE_MS)) {
    throw new RangeError(`${s} is outside the range of Date`);
  }
  return Number(value);
}

/** `Date.now()`, as a stamp. */
export function now(precision = 5): string {
  return stamp(Date.now(), precision);
}

/**
 * Milliseconds from `from` until the text of `precision` digits next changes
 * (1 to 86 400 000). Lets a display sleep exactly as long as it can.
 */
export function untilNextTick(input: MsInput, precision: number): number {
  checkPrecision(precision);
  const of = msOfDay(input);
  if (precision >= 8) return 1;
  const scale = 10 ** precision;
  const next = Math.floor((of * scale) / MS_PER_DAY) + 1;
  return Math.max(1, Math.ceil((next * MS_PER_DAY) / scale) - of);
}
