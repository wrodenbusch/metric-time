/** The {@link EMT} instant and {@link Duration} value types. */
import * as c from "./core.js";
import type { DurationUnit, DurationWordsStyle, Fields, Labels, WordsStyle, YearOverflow } from "./core.js";

const NS_PER_MS = 1_000_000n;
// Brands instead of `instanceof`: a program can hold two copies of this package (the ESM and the
// CommonJS build, or two versions), and values from one must still work with the other.
const EMT_BRAND = Symbol.for("earthmetrictime.EMT");
const DURATION_BRAND = Symbol.for("earthmetrictime.Duration");

function branded(value: unknown, brand: symbol): boolean {
  return typeof value === "object" && value !== null && (value as Record<symbol, unknown>)[brand] === true;
}
const MAX_DATE_MS = 8_640_000_000_000_000n;

function bigintOf(value: bigint | number, what: string): bigint {
  if (typeof value === "bigint") return value;
  if (typeof value === "number" && Number.isSafeInteger(value)) return BigInt(value);
  throw new TypeError(
    `${what} must be a bigint or an integer number, got ${String(value)} ` +
    "(EMT never takes binary floating point)");
}

function intOf(value: number, what: string): number {
  if (typeof value !== "number" || !Number.isSafeInteger(value)) {
    throw new TypeError(`${what} must be an integer, got ${String(value)}`);
  }
  return value;
}

/** Whole-number parts of a duration. Every part must be an integer (`number` or `bigint`). */
export interface DurationParts {
  days?: number | bigint;
  /** 1 deciday = 2 h 24 min. */
  decidays?: number | bigint;
  /** 1 centiday = 14 min 24 s. */
  centidays?: number | bigint;
  /** 1 milliday = 86.4 s. */
  millidays?: number | bigint;
  /** 1 microday = 86.4 ms. */
  microdays?: number | bigint;
  ms?: number | bigint;
  ns?: number | bigint;
}

/** An exact length of time: a bigint number of nanoseconds. Immutable. */
export class Duration {
  /** The length in nanoseconds. */
  readonly ns: bigint;

  constructor(ns: bigint | number = 0n) {
    this.ns = bigintOf(ns, "ns");
    Object.freeze(this);
  }

  /** `Duration.of({ centidays: 2 })`, `Duration.of({ millidays: 62, microdays: 500 })`. */
  static of(parts: DurationParts): Duration {
    return new Duration(
      bigintOf(parts.days ?? 0n, "days") * c.NS_PER_DAY +
      bigintOf(parts.decidays ?? 0n, "decidays") * c.NS_PER_DECIDAY +
      bigintOf(parts.centidays ?? 0n, "centidays") * c.NS_PER_CENTIDAY +
      bigintOf(parts.millidays ?? 0n, "millidays") * c.NS_PER_MILLIDAY +
      bigintOf(parts.microdays ?? 0n, "microdays") * c.NS_PER_MICRODAY +
      bigintOf(parts.ms ?? 0n, "ms") * NS_PER_MS +
      bigintOf(parts.ns ?? 0n, "ns"));
  }

  /** Strictly read a duration in words, `'2 centi'` or `'2 centidays'` (SPEC section 3b). */
  static parseWords(text: string): Duration {
    return new Duration(c.parseDurationWords(text));
  }

  /** Strictly parse `'0.0625d'`, `'2cd'`, `'62.5md'`, `'10ud'` or `'-1.5d'`; 14 digits of a day are exact. */
  static parse(text: string): Duration {
    return new Duration(c.parseDuration(text));
  }

  /**
   * In words: `'2 centi'` (style `"short"`) or `'2 centidays'` (`"formal"`); unit `"auto"` picks
   * the largest unit holding one whole. Truncated toward zero, `precision` decimals (default 0).
   */
  words(unit: DurationUnit | "auto" = "auto", style: DurationWordsStyle = "short", precision = 0): string {
    return c.durationWords(this.ns, unit, style, precision);
  }

  /** `'0.062d'`, `'2cd'`, `'62.5md'` or `'62500ud'`. Truncated toward zero. */
  format(unit: DurationUnit = "d", precision = 3): string {
    return c.formatDuration(this.ns, unit, precision);
  }

  toString(): string {
    return c.formatDuration(this.ns);
  }

  toJSON(): string {
    return this.ns.toString();
  }

  /** The bigint nanoseconds, so that `a < b` compares durations. */
  valueOf(): bigint {
    return this.ns;
  }

  /** Whole milliseconds, truncated toward zero (for `setTimeout` and friends). */
  toMilliseconds(): number {
    return Number(this.ns / NS_PER_MS);
  }

  plus(other: Duration): Duration {
    return new Duration(this.ns + other.ns);
  }

  minus(other: Duration): Duration {
    return new Duration(this.ns - other.ns);
  }

  /** Multiply by an integer. */
  times(n: number | bigint): Duration {
    return new Duration(this.ns * bigintOf(n, "n"));
  }

  negated(): Duration {
    return new Duration(-this.ns);
  }

  abs(): Duration {
    return new Duration(this.ns < 0n ? -this.ns : this.ns);
  }

  equals(other: unknown): boolean {
    return Duration.isDuration(other) && other.ns === this.ns;
  }

  /** True for a Duration from any copy of this package. */
  static isDuration(value: unknown): value is Duration {
    return branded(value, DURATION_BRAND);
  }

  /** @internal */
  get [DURATION_BRAND](): boolean {
    return true;
  }

  static readonly DAY = new Duration(c.NS_PER_DAY);
  static readonly WEEK = new Duration(7n * c.NS_PER_DAY);
  static readonly DECIDAY = new Duration(c.NS_PER_DECIDAY);
  static readonly CENTIDAY = new Duration(c.NS_PER_CENTIDAY);
  static readonly MILLIDAY = new Duration(c.NS_PER_MILLIDAY);
  static readonly MICRODAY = new Duration(c.NS_PER_MICRODAY);
}

/**
 * One instant of Earth Metric Time: bigint nanoseconds since the Unix epoch. Immutable.
 *
 * There is deliberately no `year` property: the year number is the ISO week-numbering year
 * and is called `weekYear`.
 *
 *     const t = EMT.parse("2026@346.53412");
 *     t.weekYear   // 2026
 *     t.day        // 346
 *     t.stamp(3)   // '2026@346.534'
 *     t.time()     // '534emt'
 *     t.toDate()   // 2026-12-10T12:49:07.968Z
 */
export class EMT {
  /** Nanoseconds since 1970-01-01T00:00:00Z (the canonical instant). */
  readonly unixNs: bigint;
  #fields: Fields | undefined;

  constructor(unixNs: bigint) {
    if (typeof unixNs !== "bigint") {
      throw new TypeError(
        "new EMT() needs bigint nanoseconds; use EMT.fromUnixMs(), EMT.fromDate() or EMT.parse()");
    }
    c.splitUnixNs(unixNs); // range check
    this.unixNs = unixNs;
    Object.freeze(this); // the lazily computed #fields is a private slot and stays writable
  }

  // ----- constructors -----

  /** The current instant, from `Date.now()` (millisecond resolution). */
  static now(): EMT {
    return new EMT(BigInt(Date.now()) * NS_PER_MS);
  }

  static fromUnixNs(ns: bigint): EMT {
    return new EMT(ns);
  }

  /** Integer milliseconds since the Unix epoch (`Date.now()`, `date.getTime()`). */
  static fromUnixMs(ms: number | bigint): EMT {
    return new EMT(bigintOf(ms, "ms") * NS_PER_MS);
  }

  /** Whole POSIX seconds. Fractions are refused. */
  static fromUnixSeconds(seconds: number | bigint): EMT {
    return new EMT(bigintOf(seconds, "seconds") * 1_000_000_000n);
  }

  /** From a `Date`. An invalid Date throws. */
  static fromDate(date: Date): EMT {
    // duck-typed so that a Date from another realm (an iframe, jsdom, a vm context) is accepted
    const ms = typeof date?.getTime === "function" ? Number(date.getTime()) : NaN;
    if (!Number.isFinite(ms)) throw new RangeError("fromDate() needs a valid Date");
    return new EMT(BigInt(ms) * NS_PER_MS);
  }

  /** From EMT fields. Throws a `RangeError` if the day does not exist in that week-year. */
  static of(weekYear: number, day = 0, nsOfDay: bigint = 0n): EMT {
    return new EMT(c.toUnixNs(weekYear, day, nsOfDay));
  }

  /** From a whole Modified Julian Day number plus nanoseconds into that day. */
  static fromMjd(mjdDay: number, nsOfDay: bigint = 0n): EMT {
    if (typeof nsOfDay !== "bigint" || nsOfDay < 0n || nsOfDay >= c.NS_PER_DAY) {
      throw new RangeError("time of day out of range");
    }
    return new EMT(BigInt(intOf(mjdDay, "mjdDay") - c.MJD_UNIX_EPOCH) * c.NS_PER_DAY + nsOfDay);
  }

  /**
   * Strictly parse a stamp (`2026@346.534`), restricted form (`2026emt346.534`) or day count
   * (`mjd61384.534`). The result is the earliest nanosecond of the interval the text names;
   * 14 or more digits carry an instant exactly (`EMT.parse(t.stamp(14))` equals `t`).
   */
  static parse(text: string): EMT {
    return new EMT(c.parse(text));
  }

  /** Like {@link EMT.parse}, also accepting `%40` for `@`: `'2026%40346.534'`. */
  static parseUrl(text: string): EMT {
    return new EMT(c.parseUrl(text));
  }

  /**
   * 00:00 UTC of a date written in words (SPEC section 3a), read strictly:
   * `EMT.fromWords("the 11th Thursday of Q4 2026").date()` is `'2026@346'`.
   */
  static fromWords(text: string): EMT {
    const { weekYear, day } = c.parseWords(text);
    return new EMT(c.toUnixNs(weekYear, day));
  }

  /** From ISO 8601 / RFC 3339 text, exact to the nanosecond. No offset means UTC. */
  static fromIso(text: string): EMT {
    return new EMT(c.parseIso(text));
  }

  /** -1, 0 or 1: for `array.sort(EMT.compare)`. */
  static compare(a: EMT, b: EMT): number {
    return a.unixNs < b.unixNs ? -1 : a.unixNs > b.unixNs ? 1 : 0;
  }

  // ----- fields -----

  /** All fields as a plain frozen object. */
  get fields(): Fields {
    return (this.#fields ??= Object.freeze(c.fromUnixNs(this.unixNs)));
  }

  /** The ISO 8601 week-numbering year. It is NOT the Gregorian year around New Year. */
  get weekYear(): number {
    return this.fields.weekYear;
  }

  /** Day of the week-year, counted from 0 (0-363, or 0-370 in a long year). */
  get day(): number {
    return this.fields.day;
  }

  /** Nanoseconds since 00:00 UTC. */
  get nsOfDay(): bigint {
    return this.fields.nsOfDay;
  }

  /** 0 = Monday ... 6 = Sunday. */
  get weekday(): number {
    return this.fields.weekday;
  }

  /** Week of the week-year, counted from 0 (ISO week number minus 1). */
  get week(): number {
    return this.fields.week;
  }

  /** 0-3; the value 4 means the leap week (days 364-370), which belongs to no quarter. */
  get quarter(): number {
    return this.fields.quarter;
  }

  get leapWeek(): boolean {
    return this.fields.leapWeek;
  }

  /** True if this week-year has 371 days. */
  get longYear(): boolean {
    return this.fields.longYear;
  }

  /** Modified Julian Day number (an integer). */
  get mjdDay(): number {
    return this.fields.mjdDay;
  }

  /** Whole days since 1970-01-01 (floored). */
  get unixDay(): number {
    return this.fields.mjdDay - c.MJD_UNIX_EPOCH;
  }

  /** Whole millidays elapsed today, 0-999: the three digits of `534emt`. */
  get millidays(): number {
    return Number(this.fields.nsOfDay / c.NS_PER_MILLIDAY);
  }

  /** ISO 8601 week number, 1-53 (`week + 1`). */
  get isoWeek(): number {
    return this.fields.week + 1;
  }

  /** ISO 8601 weekday, 1 = Monday ... 7 = Sunday (`weekday + 1`). */
  get isoWeekday(): number {
    return this.fields.weekday + 1;
  }

  get weekdayName(): string {
    return c.WEEKDAY_NAMES[this.fields.weekday]!;
  }

  /** Quarter label 1-4 (`quarter + 1`); `null` in the leap week, which belongs to no quarter. */
  get quarterNumber(): number | null {
    return this.fields.leapWeek ? null : this.fields.quarter + 1;
  }

  /** Week of the quarter, 1-13; `null` in the leap week. */
  get weekOfQuarter(): number | null {
    return this.fields.leapWeek ? null : Math.floor((this.fields.day % 91) / 7) + 1;
  }

  /** Four-week moon, 1-13 (an optional label, draft 7); `null` in the leap week. */
  get moon(): number | null {
    return this.fields.leapWeek ? null : Math.floor(this.fields.day / 28) + 1;
  }

  /** Day of the moon, 1-28; `null` in the leap week. */
  get dayOfMoon(): number | null {
    return this.fields.leapWeek ? null : (this.fields.day % 28) + 1;
  }

  /** Every 1-based display label (SPEC section 3a) as a plain object. */
  get labels(): Labels {
    return c.labels(this.fields.weekYear, this.fields.day);
  }

  /** Days in this week-year: 364 or 371. */
  get yearLength(): number {
    return this.fields.longYear ? 371 : 364;
  }

  // ----- written forms -----

  /** `'2026@346.53412'`: the canonical date and time. Truncated, never rounded. */
  stamp(precision = 5): string {
    return c.formatStamp(this.unixNs, precision);
  }

  /** `'2026@346'`: the whole day. */
  date(): string {
    return c.formatDate(this.unixNs);
  }

  /** `'2026emt346.53412'`: the only fallback where `@` is not allowed. */
  restricted(precision = 5): string {
    return c.formatRestricted(this.unixNs, precision);
  }

  /** `'2026%40346.53412'`: for a URL path or query (never directly after `//`). */
  url(precision = 5): string {
    return c.formatUrl(this.unixNs, precision);
  }

  /** `'@346.534'`: display only. Never stored, exchanged or parsed. */
  short(precision = 3): string {
    return c.formatShort(this.unixNs, precision);
  }

  /** `'534emt'` / `'534.12emt'`: the time of day alone. */
  time(precision = 3): string {
    return c.formatTime(this.unixNs, precision);
  }

  /** `'.534'`: clock faces only. */
  clock(precision = 3): string {
    return c.formatClock(this.unixNs, precision);
  }

  /** `'mjd61384.53412'`: the labelled Modified Julian Date. */
  mjd(precision = 5): string {
    return c.formatMjd(this.unixNs, precision);
  }

  /**
   * The day written out in English (SPEC section 3a). Default style `"quarter"`:
   * `'the 11th Thursday of Q4 2026'`; also `"day"`, `"season"`, `"year"`, `"week"` and the
   * `"display"` line `'Thursday · week 50 · Q4'`.
   */
  words(style: WordsStyle = "quarter"): string {
    return c.words(this.fields.weekYear, this.fields.day, style);
  }

  /** The time of day as it is said in English: `'five thirty-four E M T'`. */
  spoken(): string {
    return c.spoken(this.millidays);
  }

  /** ISO 8601 UTC text with 0-9 fraction digits, e.g. for the timestamp field of a log record. */
  toIso(precision = 9): string {
    return c.formatIso(this.unixNs, precision);
  }

  /** The stamp at the default precision (5 digits). */
  toString(): string {
    return c.formatStamp(this.unixNs);
  }

  /**
   * The shortest lossless stamp (at most 14 digits), so `JSON.stringify` works and
   * `EMT.parse(JSON.parse(text))` gives the same instant back (SPEC section 3).
   */
  toJSON(): string {
    return this.lossless();
  }

  /** The bigint nanoseconds, so that `a < b` and `a > b` compare instants. */
  valueOf(): bigint {
    return this.unixNs;
  }

  get [Symbol.toStringTag](): string {
    return "EMT";
  }

  // ----- conversions -----

  /** Whole milliseconds since the Unix epoch, floored. Throws if not a safe integer. */
  toUnixMs(): number {
    const ms = c.floorDiv(this.unixNs, NS_PER_MS);
    if (ms > BigInt(Number.MAX_SAFE_INTEGER) || ms < -BigInt(Number.MAX_SAFE_INTEGER)) {
      throw new RangeError(`${this.stamp()} does not fit in a millisecond number`);
    }
    return Number(ms);
  }

  /** Whole POSIX seconds, floored. */
  toUnixSeconds(): bigint {
    return c.floorDiv(this.unixNs, 1_000_000_000n);
  }

  /** A `Date`, floored to the millisecond. Throws outside Date's range (about ±273 000 years). */
  toDate(): Date {
    const ms = c.floorDiv(this.unixNs, NS_PER_MS);
    if (ms > MAX_DATE_MS || ms < -MAX_DATE_MS) {
      throw new RangeError(`${this.stamp()} is outside the range of Date`);
    }
    return new Date(Number(ms));
  }

  // ----- arithmetic -----

  plus(duration: Duration): EMT {
    if (!Duration.isDuration(duration)) throw new TypeError("plus() needs a Duration");
    return new EMT(this.unixNs + duration.ns);
  }

  minus(duration: Duration): EMT {
    if (!Duration.isDuration(duration)) throw new TypeError("minus() needs a Duration");
    return new EMT(this.unixNs - duration.ns);
  }

  /** The duration from `earlier` to this instant (negative if this one is earlier). */
  since(earlier: EMT): Duration {
    if (!EMT.isEMT(earlier)) throw new TypeError("since() needs an EMT");
    return new Duration(this.unixNs - earlier.unixNs);
  }

  /** The duration from this instant to `later`. */
  until(later: EMT): Duration {
    if (!EMT.isEMT(later)) throw new TypeError("until() needs an EMT");
    return new Duration(later.unixNs - this.unixNs);
  }

  plusDays(n: number): EMT {
    return new EMT(this.unixNs + BigInt(intOf(n, "n")) * c.NS_PER_DAY);
  }

  plusWeeks(n: number): EMT {
    return new EMT(this.unixNs + BigInt(intOf(n, "n")) * 7n * c.NS_PER_DAY);
  }

  /**
   * Same day number and time of day, `n` week-years on. A leap-week day (364-370) landing in a
   * short year clamps to day 363; `{ overflow: "raise" }` throws a `RangeError` instead.
   */
  plusYears(n: number, options: { overflow?: YearOverflow } = {}): EMT {
    const f = this.fields;
    const r = c.plusYears(f.weekYear, f.day, n, options.overflow ?? "clamp");
    return new EMT(c.toUnixNs(r.weekYear, r.day, f.nsOfDay));
  }

  startOfDay(): EMT {
    return new EMT(this.unixNs - this.fields.nsOfDay);
  }

  /** Monday 00:00 UTC of this week. */
  startOfWeek(): EMT {
    return new EMT(BigInt(this.unixDay - this.fields.weekday) * c.NS_PER_DAY);
  }

  /**
   * 00:00 UTC of the next nth given weekday of a quarter strictly after this instant:
   * `t.nextQuarterly(3, 1)` is the next "third Monday of the quarter". `n` is 1-13 or
   * -1..-13 (from the end); `isoWeekday` is 1 = Monday ... 7 = Sunday.
   */
  nextQuarterly(n: number, isoWeekday: number): EMT {
    return new EMT(c.nextQuarterly(this.unixNs, n, isoWeekday));
  }

  /** Day 0 of this week-year. */
  startOfWeekYear(): EMT {
    return new EMT(BigInt(c.yearStart(this.fields.weekYear)) * c.NS_PER_DAY);
  }

  /**
   * What `EMT.parse(this.stamp(precision))` gives: the earliest instant of the interval that
   * the stamp names.
   */
  truncate(precision: number): EMT {
    c.checkPrecision(precision);
    const unit = 10n ** BigInt(precision);
    const rem = this.fields.nsOfDay;
    return new EMT(this.unixNs - rem + c.earliest((rem * unit) / c.NS_PER_DAY, unit));
  }

  /**
   * The shortest stamp that parses back to exactly this instant (never more than 14 digits).
   * Use it, or `unixNs`, when text must not lose precision.
   */
  lossless(): string {
    for (let precision = 0; precision < 14; precision++) {
      const text = c.formatStamp(this.unixNs, precision);
      if (c.parse(text) === this.unixNs) return text;
    }
    return c.formatStamp(this.unixNs, 14);
  }

  equals(other: unknown): boolean {
    return EMT.isEMT(other) && other.unixNs === this.unixNs;
  }

  /** True for an EMT value from any copy of this package. */
  static isEMT(value: unknown): value is EMT {
    return branded(value, EMT_BRAND);
  }

  /** @internal */
  get [EMT_BRAND](): boolean {
    return true;
  }
}
