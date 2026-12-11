/**
 * Integer core of Earth Metric Time: a port of `reference/emt_ref.py`.
 *
 * Instants are `bigint` nanoseconds since the Unix epoch (POSIX time: every day is exactly
 * 86 400 s). All divisions are floor divisions; all fractions are truncated, never rounded.
 * Calendar numbers (week-year, day, weekday ...) are small and are plain `number`s.
 */

export const NS_PER_DAY = 86_400_000_000_000n;
export const NS_PER_DECIDAY = 8_640_000_000_000n;
export const NS_PER_CENTIDAY = 864_000_000_000n;
export const NS_PER_MILLIDAY = 86_400_000_000n;
export const NS_PER_MICRODAY = 86_400_000n;
export const MS_PER_DAY = 86_400_000;
/** MJD of 1970-01-01. */
export const MJD_UNIX_EPOCH = 40_587;
export const MAX_FRACTION_DIGITS = 18;
export const SPEC_VERSION = "1.0-draft7";
export const WEEKDAY_NAMES = [
  "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday",
] as const;

/**
 * Calendar numbers are JavaScript numbers, so the range is finite: week-years of at most ten
 * digits (about ±10 billion years), which keeps every intermediate value an exact integer.
 */
const MAX_WEEK_YEAR = 9_999_999_999;
const MAX_UNIX_DAY = 3_660_000_000_000;

/** A string is not a valid Earth Metric Time form (parsing is strict). */
export class EMTParseError extends RangeError {
  constructor(message: string) {
    super(message);
    this.name = "EMTParseError";
  }
}

/** The calendar part of an instant. Days, weeks, weekdays and quarters count from 0. */
export interface CalendarFields {
  /** ISO 8601 week-numbering year. NOT the Gregorian year. */
  readonly weekYear: number;
  /** 0-363, or 0-370 in a long year. */
  readonly day: number;
  /** 0 = Monday ... 6 = Sunday. */
  readonly weekday: number;
  /** `floor(day / 7)`. */
  readonly week: number;
  /** `floor(day / 91)`; the value 4 means the leap week. */
  readonly quarter: number;
  /** `day >= 364`. */
  readonly leapWeek: boolean;
  /** The week-year has 371 days. */
  readonly longYear: boolean;
  /** Modified Julian Day number. */
  readonly mjdDay: number;
}

/** Every field of an instant (SPEC section 5.1). */
export interface Fields extends CalendarFields {
  /** Nanoseconds since 00:00 UTC, `0n <= nsOfDay < 86_400_000_000_000n`. */
  readonly nsOfDay: bigint;
}

// ---------- floor division ----------

/** Floor division for bigint (`/` truncates toward zero). */
export function floorDiv(a: bigint, b: bigint): bigint {
  const q = a / b;
  return a % b !== 0n && (a < 0n) !== (b < 0n) ? q - 1n : q;
}

/** Floor modulo for bigint: the result has the sign of `b`. */
export function floorMod(a: bigint, b: bigint): bigint {
  const r = a % b;
  return r !== 0n && (r < 0n) !== (b < 0n) ? r + b : r;
}

/** Floor division of safe integers held in doubles (exact below 2**53). */
const fdiv = (a: number, b: number): number => Math.floor(a / b);
const fmod = (a: number, b: number): number => a - Math.floor(a / b) * b;

function int(value: number, what: string): number {
  if (typeof value !== "number" || !Number.isSafeInteger(value)) {
    throw new TypeError(`${what} must be an integer, got ${String(value)}`);
  }
  return value;
}

// ---------- calendar arithmetic on day numbers (all divisions are FLOOR divisions) ----------

/** Days since 1970-01-01 of a proleptic Gregorian date. */
export function daysFromCivil(y: number, m: number, d: number): number {
  y -= m <= 2 ? 1 : 0;
  const era = fdiv(y, 400);
  const yoe = y - era * 400;
  const doy = fdiv(153 * (m + (m > 2 ? -3 : 9)) + 2, 5) + d - 1;
  const doe = yoe * 365 + fdiv(yoe, 4) - fdiv(yoe, 100) + doy;
  return era * 146097 + doe - 719468;
}

/** Proleptic Gregorian [y, m, d] of a day counted from 1970-01-01. */
export function civilFromDays(unixDay: number): [number, number, number] {
  const z = unixDay + 719468;
  const era = fdiv(z, 146097);
  const doe = z - era * 146097;
  const yoe = fdiv(doe - fdiv(doe, 1460) + fdiv(doe, 36524) - fdiv(doe, 146096), 365);
  const doy = doe - (365 * yoe + fdiv(yoe, 4) - fdiv(yoe, 100));
  const mp = fdiv(5 * doy + 2, 153);
  const d = doy - fdiv(153 * mp + 2, 5) + 1;
  const m = mp + (mp < 10 ? 3 : -9);
  return [yoe + era * 400 + (m <= 2 ? 1 : 0), m, d];
}

/** 0 = Monday ... 6 = Sunday; 1970-01-01 was a Thursday. */
export function weekdayOfUnixDay(unixDay: number): number {
  return fmod(unixDay + 3, 7);
}

/** Unix day of day 0 of a week-year: the Monday of the week containing 4 January. */
export function yearStart(weekYear: number): number {
  const jan4 = daysFromCivil(int(weekYear, "weekYear"), 1, 4);
  return jan4 - weekdayOfUnixDay(jan4);
}

/** 364 or 371. */
export function yearLength(weekYear: number): number {
  return yearStart(weekYear + 1) - yearStart(weekYear);
}

export function isLongYear(weekYear: number): boolean {
  return yearLength(weekYear) === 371;
}

/** The calendar fields of a whole day number (days since 1970-01-01). */
export function calendarOfUnixDay(unixDay: number): CalendarFields {
  if (!Number.isSafeInteger(unixDay) || Math.abs(unixDay) > MAX_UNIX_DAY) {
    throw new RangeError("instant is outside the supported range");
  }
  const weekday = fmod(unixDay + 3, 7);
  const weekYear = civilFromDays(unixDay - weekday + 3)[0]; // the year of this week's Thursday
  const start = yearStart(weekYear);
  const day = unixDay - start;
  return {
    weekYear,
    day,
    weekday,
    week: fdiv(day, 7),
    quarter: fdiv(day, 91),
    leapWeek: day >= 364,
    longYear: yearStart(weekYear + 1) - start === 371,
    mjdDay: unixDay + MJD_UNIX_EPOCH,
  };
}

function ns(value: bigint, what = "unixNs"): bigint {
  if (typeof value !== "bigint") {
    throw new TypeError(`${what} must be a bigint (EMT never takes binary floating point)`);
  }
  return value;
}

/** Split an instant into [unixDay, nsOfDay]. */
export function splitUnixNs(unixNs: bigint): [number, bigint] {
  const day = floorDiv(ns(unixNs), NS_PER_DAY);
  if (day > BigInt(MAX_UNIX_DAY) || day < -BigInt(MAX_UNIX_DAY)) {
    throw new RangeError("instant is outside the supported range");
  }
  return [Number(day), unixNs - day * NS_PER_DAY];
}

/** Every field of the instant `unixNs` (bigint nanoseconds since the Unix epoch). */
export function fromUnixNs(unixNs: bigint): Fields {
  const [unixDay, nsOfDay] = splitUnixNs(unixNs);
  return { ...calendarOfUnixDay(unixDay), nsOfDay };
}

/** Fields -> bigint nanoseconds since the Unix epoch. The day must exist in that week-year. */
export function toUnixNs(weekYear: number, day: number, nsOfDay: bigint = 0n): bigint {
  int(weekYear, "weekYear");
  int(day, "day");
  ns(nsOfDay, "nsOfDay");
  if (Math.abs(weekYear) > MAX_WEEK_YEAR) throw new RangeError("week-year is outside the supported range");
  if (!(day >= 0 && day < yearLength(weekYear))) {
    throw new RangeError(`day ${day} out of range for week-year ${weekYear}`);
  }
  if (!(nsOfDay >= 0n && nsOfDay < NS_PER_DAY)) throw new RangeError("time of day out of range");
  return BigInt(yearStart(weekYear) + day) * NS_PER_DAY + nsOfDay;
}

export type YearOverflow = "clamp" | "raise";

/**
 * Same day number `n` week-years on. A leap-week day (364-370) landing in a short year clamps
 * to day 363, or throws a `RangeError` with `overflow: "raise"`.
 */
export function plusYears(
  weekYear: number, day: number, n: number, overflow: YearOverflow = "clamp",
): { weekYear: number; day: number; clamped: boolean } {
  if (overflow !== "clamp" && overflow !== "raise") {
    throw new RangeError("overflow must be 'clamp' or 'raise'");
  }
  const y = int(weekYear, "weekYear") + int(n, "n");
  if (int(day, "day") >= yearLength(y)) {
    if (overflow !== "clamp") throw new RangeError(`day ${day} does not exist in week-year ${y}`);
    return { weekYear: y, day: 363, clamped: true };
  }
  return { weekYear: y, day, clamped: false };
}

// ---------- formatting (fractions are TRUNCATED, never rounded) ----------

export function checkPrecision(precision: number, lowest = 0): number {
  if (typeof precision !== "number" || !Number.isInteger(precision)) {
    throw new TypeError("precision must be an integer");
  }
  if (precision < lowest || precision > MAX_FRACTION_DIGITS) {
    throw new RangeError(`precision must be between ${lowest} and ${MAX_FRACTION_DIGITS}`);
  }
  return precision;
}

const POW10: bigint[] = Array.from({ length: 19 }, (_, i) => 10n ** BigInt(i));

/** The first `precision` decimals of the day fraction, truncated. */
export function fracDigits(nsOfDay: bigint, precision: number): string {
  if (precision === 0) return "";
  return ((nsOfDay * POW10[precision]!) / NS_PER_DAY).toString().padStart(precision, "0");
}

export function formatWeekYear(y: number): string {
  return (y < 0 ? "-" : "") + String(Math.abs(y)).padStart(4, "0");
}

const pad3 = (n: number): string => String(n).padStart(3, "0");

function stampWith(unixNs: bigint, precision: number, sep: string): string {
  checkPrecision(precision);
  const [unixDay, nsOfDay] = splitUnixNs(unixNs);
  const c = calendarOfUnixDay(unixDay);
  const s = formatWeekYear(c.weekYear) + sep + pad3(c.day);
  return precision ? s + "." + fracDigits(nsOfDay, precision) : s;
}

/** `'2026@346.53412'`. Precision 0 gives the date alone, `'2026@346'`. */
export function formatStamp(unixNs: bigint, precision = 5): string {
  return stampWith(unixNs, precision, "@");
}

/** `'2026@346'`: a whole day. */
export function formatDate(unixNs: bigint): string {
  return stampWith(unixNs, 0, "@");
}

/** `'2026emt346.53412'`: the one fallback for identifiers that forbid `@`. */
export function formatRestricted(unixNs: bigint, precision = 5): string {
  return stampWith(unixNs, precision, "emt");
}

/** `'2026%40346.53412'`: for use inside a URL path or query. */
export function formatUrl(unixNs: bigint, precision = 5): string {
  return stampWith(unixNs, precision, "%40");
}

/** `'@346.534'`: DISPLAY ONLY (year implied). Never stored, never parsed. */
export function formatShort(unixNs: bigint, precision = 3): string {
  checkPrecision(precision);
  const [unixDay, nsOfDay] = splitUnixNs(unixNs);
  const s = "@" + pad3(calendarOfUnixDay(unixDay).day);
  return precision ? s + "." + fracDigits(nsOfDay, precision) : s;
}

/** `'534emt'` or `'534.12emt'`: millidays, then decimals of a milliday. precision >= 3. */
export function formatTime(unixNs: bigint, precision = 3): string {
  if (Number.isInteger(precision) && precision < 3) {
    throw new RangeError("a time alone has at least three digits");
  }
  checkPrecision(precision, 3);
  const d = fracDigits(floorMod(ns(unixNs), NS_PER_DAY), precision);
  return d.slice(0, 3) + (precision > 3 ? "." + d.slice(3) : "") + "emt";
}

/** `'.534'`: clock faces only. Never stored or exchanged. */
export function formatClock(unixNs: bigint, precision = 3): string {
  checkPrecision(precision, 1);
  return "." + fracDigits(floorMod(ns(unixNs), NS_PER_DAY), precision);
}

/** `'mjd61384.53412'`: the Modified Julian Date, truncated toward minus infinity. */
export function formatMjd(unixNs: bigint, precision = 5): string {
  checkPrecision(precision);
  const scale = POW10[precision]!;
  let units = floorDiv((ns(unixNs) + BigInt(MJD_UNIX_EPOCH) * NS_PER_DAY) * scale, NS_PER_DAY);
  const sign = units < 0n ? "-" : "";
  if (units < 0n) units = -units;
  const whole = units / scale;
  const frac = units % scale;
  return `mjd${sign}${whole}` + (precision ? "." + frac.toString().padStart(precision, "0") : "");
}

// ---------- parsing (strict) ----------

const STAMP = /^(-?)([0-9]{4,})(@|emt)([0-9]{3})(?:\.([0-9]{1,18}))?$/;
const MJD = /^(?:mjd|MJD ?)(-?)([0-9]+)(?:\.([0-9]{1,18}))?$/;
const TIME = /^([0-9]{3})(?:\.([0-9]{1,15}))?(?:emt| EMT)$/;
const STAMP_SHAPE = /^-?[0-9]{4,}@[0-9]{3}(?:\.[0-9]{1,18})?$/;

/**
 * Earliest whole tick inside [units/scale, (units+1)/scale) days, where a day has `perDay`
 * ticks (nanoseconds by default); if the interval is narrower than a tick and contains none,
 * the floor of its start. This makes parse(format(t, p)) equal t exactly once p >= 14, and
 * format(parse(s), p) equal s for every s that format can produce.
 */
export function earliest(units: bigint, scale: bigint, perDay: bigint = NS_PER_DAY): bigint {
  const c = -floorDiv(-units * perDay, scale); // ceiling of the interval start
  return c * scale < (units + 1n) * perDay ? c : floorDiv(units * perDay, scale);
}

function fracToTicks(digits: string | undefined, perDay: bigint = NS_PER_DAY): bigint {
  return digits ? earliest(BigInt(digits), POW10[digits.length]!, perDay) : 0n;
}

/**
 * Stamp (`'2026@346.534'`), restricted form (`'2026emt346.534'`) or day count
 * (`'mjd61384.534'`, `'MJD 61384.534'`) -> Unix ns: the earliest nanosecond inside the interval
 * the text names (its start, for up to 11 fraction digits).
 * Strict: the whole string must match. Throws {@link EMTParseError}.
 */
export function parse(s: string): bigint {
  return parseTicks(s, NS_PER_DAY);
}

/**
 * {@link parse} at another resolution: the result counts ticks since the Unix epoch, with
 * `perDay` ticks in a day (`86_400_000n` for milliseconds). The rule is the same at every
 * resolution: the earliest representable instant inside the named interval.
 */
export function parseTicks(s: string, perDay: bigint): bigint {
  if (typeof s !== "string") throw new TypeError("parse() needs a string");
  let m = STAMP.exec(s);
  if (m) {
    const sign = m[1]!, y = m[2]!, d = m[4]!, f = m[5];
    if ((y.length > 4 && y[0] === "0") || (sign && /^0+$/.test(y))) {
      throw new EMTParseError(`non-canonical year: ${JSON.stringify(s)}`);
    }
    if (y.length > 10) throw new EMTParseError(`year outside the supported range: ${JSON.stringify(s)}`);
    const weekYear = sign ? -Number(y) : Number(y);
    const day = Number(d);
    if (day >= yearLength(weekYear)) {
      throw new EMTParseError(`day ${day} out of range for week-year ${weekYear}: ${JSON.stringify(s)}`);
    }
    return BigInt(yearStart(weekYear) + day) * perDay + fracToTicks(f, perDay);
  }
  m = MJD.exec(s);
  if (m) {
    const sign = m[1]!, n = m[2]!, f = m[3] ?? "";
    if (n.length > 1 && n[0] === "0") {
      throw new EMTParseError(`non-canonical day count: ${JSON.stringify(s)}`);
    }
    let units = BigInt(n + f);
    if (sign) {
      if (units === 0n) throw new EMTParseError(`negative zero: ${JSON.stringify(s)}`);
      units = -units;
    }
    if (n.length > 13) throw new EMTParseError(`day count outside the supported range: ${JSON.stringify(s)}`);
    const out = earliest(units, POW10[f.length]!, perDay) - BigInt(MJD_UNIX_EPOCH) * perDay;
    if (out > BigInt(MAX_UNIX_DAY) * perDay || out < -BigInt(MAX_UNIX_DAY) * perDay) {
      throw new EMTParseError(`day count outside the supported range: ${JSON.stringify(s)}`);
    }
    return out;
  }
  throw new EMTParseError(`not an Earth Metric Time string: ${JSON.stringify(s)}`);
}

/** Like {@link parse}, but also accepts the `%40` spelling of `@`. */
export function parseUrl(s: string): bigint {
  if (typeof s !== "string") throw new TypeError("parseUrl() needs a string");
  return parse(s.replace("%40", "@"));
}

/** `'534emt'`, `'534.12emt'`, `'534 EMT'` -> ns of day (a time alone is not an instant). */
export function parseTime(s: string): bigint {
  if (typeof s !== "string") throw new TypeError("parseTime() needs a string");
  const m = TIME.exec(s);
  if (!m) throw new EMTParseError(`not an Earth Metric Time time of day: ${JSON.stringify(s)}`);
  return fracToTicks(m[1]! + (m[2] ?? ""));
}

/**
 * True if `s` is a valid EMT stamp such as `'2026@346.534'`.
 *
 * Use it as a guard BEFORE e-mail, `user@host` or @-mention detection (SPEC section 4):
 * a stamp has the shape of an e-mail address and naive validators accept it.
 */
export function isStamp(s: unknown): s is string {
  if (typeof s !== "string" || !STAMP_SHAPE.test(s)) return false;
  try {
    parse(s);
    return true;
  } catch {
    return false;
  }
}

// ---------- durations ----------

/** The units of duration (SPEC section 3b), in nanoseconds. */
export const DAY = NS_PER_DAY;
/** `dd`: 8 640 000 000 000 ns, 2 h 24 min. */
export const DECIDAY = NS_PER_DECIDAY;
/** `cd`: 864 000 000 000 ns, 14 min 24 s. */
export const CENTIDAY = NS_PER_CENTIDAY;
/** `md`: 86 400 000 000 ns, 86.4 s. */
export const MILLIDAY = NS_PER_MILLIDAY;
/** `ud` (`µd`): 86 400 000 ns, 0.0864 s. */
export const MICRODAY = NS_PER_MICRODAY;

export type DurationUnit = "d" | "dd" | "cd" | "md" | "ud" | "µd";
/** The five units, largest first, as in the reference's `UNITS`. */
export const DURATION_UNITS: ReadonlyArray<{ readonly name: string; readonly symbol: DurationUnit; readonly ns: bigint }> =
  Object.freeze([
    { name: "DAY", symbol: "d", ns: DAY }, { name: "DECIDAY", symbol: "dd", ns: DECIDAY },
    { name: "CENTIDAY", symbol: "cd", ns: CENTIDAY }, { name: "MILLIDAY", symbol: "md", ns: MILLIDAY },
    { name: "MICRODAY", symbol: "ud", ns: MICRODAY },
  ].map((u) => Object.freeze(u as { name: string; symbol: DurationUnit; ns: bigint })));
const UNITS: Record<string, bigint> = { d: 1n, dd: 10n, cd: 100n, md: 1000n, ud: 1_000_000n, "µd": 1_000_000n };

/**
 * Decimal days (`'0.062d'`), decidays (`'dd'`), centidays (`'2cd'`), millidays (`'62.500md'`)
 * or microdays (`'ud'`). Truncated toward zero. The default output (days, 3 digits) is unchanged.
 */
export function formatDuration(durationNs: bigint, unit: DurationUnit = "d", precision = 3): string {
  checkPrecision(precision);
  const perDay = UNITS[unit];
  if (perDay === undefined || !Object.prototype.hasOwnProperty.call(UNITS, unit)) {
    throw new RangeError("unit must be 'd', 'dd', 'cd', 'md' or 'ud'");
  }
  const scale = POW10[precision]!;
  const abs = ns(durationNs, "durationNs") < 0n ? -durationNs : durationNs;
  const units = (abs * perDay * scale) / NS_PER_DAY;
  const sign = durationNs < 0n && units !== 0n ? "-" : "";
  return `${sign}${units / scale}` +
    (precision ? "." + (units % scale).toString().padStart(precision, "0") : "") +
    (unit === "µd" ? "ud" : unit);
}

const DUR = /^(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|dd|cd|md|ud|µd)$/;

/**
 * `'0.0625d'`, `'2cd'`, `'62.5md'`, `'10ud'`, `'-1.5d'` -> signed nanoseconds: the smallest magnitude
 * inside the written interval (the same rule as for instants), so format(parse(s)) equals s and
 * 14 digits of a day carry a nanosecond exactly. Strict: no whitespace, no leading zeros beyond
 * a single 0.
 */
export function parseDuration(s: string): bigint {
  const m = typeof s === "string" ? DUR.exec(s) : null;
  if (!m) throw new EMTParseError(`not an Earth Metric Time duration: ${JSON.stringify(s)}`);
  const n = m[2]!, f = m[3] ?? "";
  if (n.length > 1 && n[0] === "0") throw new EMTParseError(`non-canonical duration: ${JSON.stringify(s)}`);
  // the same rule as for instants, applied to the magnitude
  const out = earliest(BigInt(n + f), UNITS[m[4]!]! * POW10[f.length]!);
  return m[1] ? -out : out;
}

// ---------- durations in words (SPEC section 3b) ----------

export type DurationWordsStyle = "short" | "formal";
const DW: Record<DurationWordsStyle, Record<string, readonly [string, string]>> = {
  formal: { d: ["day", "days"], dd: ["deciday", "decidays"], cd: ["centiday", "centidays"],
    md: ["milliday", "millidays"], ud: ["microday", "microdays"] },
  short: { d: ["day", "days"], dd: ["deci", "deci"], cd: ["centi", "centi"], md: ["milli", "milli"],
    ud: ["micro", "micro"] },
};
// every name -> its unit, and whether it goes with 1 ("one"), anything else ("many") or both ("any")
const DW_WORDS = new Map<string, [string, "one" | "many" | "any"]>();
for (const sym of Object.keys(DW.formal)) {
  for (const style of [DW.formal, DW.short]) {
    const [one, many] = style[sym]!;
    if (!DW_WORDS.has(one)) DW_WORDS.set(one, [sym, "one"]);
    DW_WORDS.set(many, [sym, many !== one ? "many" : "any"]);
  }
}
const DW_RX = /^(-?[0-9]+(?:\.[0-9]{1,18})?) ([a-z]+)$/;

/** The largest unit of which the duration holds at least one whole; microdays below that. */
function autoUnit(durationNs: bigint): DurationUnit {
  const abs = durationNs < 0n ? -durationNs : durationNs;
  for (const u of DURATION_UNITS) if (abs >= u.ns) return u.symbol;
  return "ud";
}

/**
 * A duration in words: `'2 centi'` (style `"short"`, the default) or `'2 centidays'` (`"formal"`).
 * The number is exactly {@link formatDuration}'s (truncated toward zero, `precision` decimals,
 * default 0); the unit name is singular only when that number is exactly `1` or `-1`. Unit
 * `"auto"` (the default) picks the largest unit with at least one whole: 30 minutes is
 * `'2 centi'`, 3 hours `'1 deci'`, 36 hours `'1 day'`.
 */
export function durationWords(
  durationNs: bigint, unit: DurationUnit | "auto" = "auto", style: DurationWordsStyle = "short", precision = 0,
): string {
  ns(durationNs, "durationNs");
  let u: string = unit === "auto" ? autoUnit(durationNs) : unit;
  if (u === "µd") u = "ud";
  const table = Object.prototype.hasOwnProperty.call(DW, style) ? DW[style] : undefined;
  if (!table) throw new RangeError(`style must be 'short' or 'formal', got ${JSON.stringify(style)}`);
  const names = Object.prototype.hasOwnProperty.call(table, u) ? table[u] : undefined;
  if (!names) throw new RangeError("unit must be 'auto', 'd', 'dd', 'cd', 'md' or 'ud'");
  const num = formatDuration(durationNs, u as DurationUnit, precision).slice(0, -u.length);
  return `${num} ${num.replace(/^-/, "") === "1" ? names[0] : names[1]}`;
}

/**
 * Strict inverse of {@link durationWords}, both styles: `'2 centi'`, `'1 deciday'`, `'0.5 days'`
 * -> signed nanoseconds (the earliest instant of the interval, as {@link parseDuration}). Exact
 * spacing and lower case; a singular name only with exactly 1 or -1, a plural never with them.
 */
export function parseDurationWords(s: string): bigint {
  const m = typeof s === "string" ? DW_RX.exec(s) : null;
  const entry = m ? DW_WORDS.get(m[2]!) : undefined;
  if (!m || !entry) throw new EMTParseError(`not an Earth Metric Time duration in words: ${JSON.stringify(s)}`);
  const num = m[1]!, one = num.replace(/^-/, "") === "1";
  if (entry[1] === "one" && !one) throw new EMTParseError(`singular unit name needs the number 1: ${JSON.stringify(s)}`);
  if (entry[1] === "many" && one) throw new EMTParseError(`plural unit name with the number 1: ${JSON.stringify(s)}`);
  return parseDuration(num + entry[0]);
}

const ONES = ("zero one two three four five six seven eight nine ten eleven twelve thirteen " +
  "fourteen fifteen sixteen seventeen eighteen nineteen").split(" ");
const TENS = "_ _ twenty thirty forty fifty sixty seventy eighty ninety".split(" ");

/**
 * English spoken form of a three-digit time: `534` -> `'five thirty-four E M T'`.
 * First digit as a word, then the last two digits as a number: `00` is "hundred", `0n` is
 * "oh n", a leading 0 is "zero". The suffix is always said.
 */
export function spoken(millidays: number): string {
  if (typeof millidays !== "number" || !Number.isInteger(millidays)) {
    throw new TypeError("millidays must be an integer");
  }
  if (millidays < 0 || millidays > 999) throw new RangeError("millidays out of range");
  const h = Math.floor(millidays / 100), r = millidays % 100;
  const tail = r === 0 ? "hundred"
    : r < 10 ? "oh " + ONES[r]
    : r < 20 ? ONES[r]!
    : TENS[Math.floor(r / 10)] + (r % 10 ? "-" + ONES[r % 10] : "");
  return `${ONES[h]} ${tail} E M T`;
}

// ---------- weeks, quarters and dates in words (SPEC section 3a, English) ----------

/** Casual names of the quarters, Q1-Q4 (northern hemisphere; names, not astronomical seasons). */
export const SEASON_NAMES = ["Winter", "Spring", "Summer", "Fall"] as const;

/**
 * 1-based display labels of a day (SPEC section 3a). The 0-based `week`, `weekday` and
 * `quarter` fields remain the ones to do arithmetic with.
 */
export interface Labels {
  /** ISO 8601 week number, 1-53. */
  readonly isoWeek: number;
  /** ISO 8601 weekday, 1 = Monday ... 7 = Sunday. */
  readonly isoWeekday: number;
  /** 1-4; `null` in the leap week, which belongs to no quarter. */
  readonly quarterNumber: number | null;
  /** 1-13; `null` in the leap week. */
  readonly weekOfQuarter: number | null;
  /** "Monday" ... "Sunday". */
  readonly weekdayName: string;
  /** Days 364-370 of a long year. */
  readonly leapWeek: boolean;
  /** Four-week moon, 1-13 (draft 7, optional label); `null` in the leap week. */
  readonly moon: number | null;
  /** Day of the moon, 1-28; `null` in the leap week. */
  readonly dayOfMoon: number | null;
}

/** The written-out styles of {@link words}. */
export type WordsStyle = "day" | "quarter" | "season" | "year" | "week" | "moon" | "display";
export const WORDS_STYLES: readonly WordsStyle[] = ["day", "quarter", "season", "year", "week", "moon", "display"];

function checkDay(weekYear: number, day: number): void {
  int(weekYear, "weekYear");
  int(day, "day");
  if (Math.abs(weekYear) > MAX_WEEK_YEAR) throw new RangeError("week-year is outside the supported range");
  if (!(day >= 0 && day < yearLength(weekYear))) {
    throw new RangeError(`day ${day} out of range for week-year ${weekYear}`);
  }
}

/** English ordinal: 1 -> "1st", 11 -> "11th", 22 -> "22nd". */
export function ordinal(n: number): string {
  int(n, "n");
  const m100 = ((n % 100) + 100) % 100, m10 = m100 % 10;
  const suf = m100 >= 10 && m100 <= 20 ? "th" : m10 === 1 ? "st" : m10 === 2 ? "nd" : m10 === 3 ? "rd" : "th";
  return `${n}${suf}`;
}

/** 1-based display labels for a day of a week-year. */
export function labels(weekYear: number, day: number): Labels {
  checkDay(weekYear, day);
  const leapWeek = day >= 364;
  return {
    isoWeek: fdiv(day, 7) + 1,
    isoWeekday: (day % 7) + 1,
    quarterNumber: leapWeek ? null : fdiv(day, 91) + 1,
    weekOfQuarter: leapWeek ? null : fdiv(day % 91, 7) + 1,
    weekdayName: WEEKDAY_NAMES[day % 7]!,
    leapWeek,
    moon: leapWeek ? null : fdiv(day, 28) + 1,
    dayOfMoon: leapWeek ? null : (day % 28) + 1,
  };
}

/**
 * English written-out form of a day (SPEC section 3a), for 2026@346:
 *
 * - `"day"`: "2026 day 346"
 * - `"quarter"` (default): "the 11th Thursday of Q4 2026"
 * - `"season"`: "the 11th Thursday of Fall 2026"
 * - `"year"`: "the 50th Thursday of 2026"
 * - `"week"`: "Thursday of week 50, 2026"
 * - `"moon"`: "moon 13, day 11, 2026" (four-week moons, draft 7)
 * - `"display"`: "Thursday · week 50 · Q4"
 *
 * In the leap week the quarter, season and moon styles give "leap Thursday 2026" and the display
 * line "Thursday · leap week".
 */
export function words(weekYear: number, day: number, style: WordsStyle = "quarter"): string {
  const L = labels(weekYear, day);
  const wd = L.weekdayName, y = formatWeekYear(weekYear);
  switch (style) {
    case "day":
      return `${y} day ${pad3(day)}`;
    case "display":
      return L.leapWeek ? `${wd} · leap week` : `${wd} · week ${L.isoWeek} · Q${L.quarterNumber}`;
    case "quarter":
      return L.leapWeek ? `leap ${wd} ${y}` : `the ${ordinal(L.weekOfQuarter!)} ${wd} of Q${L.quarterNumber} ${y}`;
    case "season":
      return L.leapWeek ? `leap ${wd} ${y}`
        : `the ${ordinal(L.weekOfQuarter!)} ${wd} of ${SEASON_NAMES[L.quarterNumber! - 1]} ${y}`;
    case "year":
      return `the ${ordinal(L.isoWeek)} ${wd} of ${y}`;
    case "week":
      return `${wd} of week ${L.isoWeek}, ${y}`;
    case "moon":
      return L.leapWeek ? `leap ${wd} ${y}` : `moon ${L.moon}, day ${L.dayOfMoon}, ${y}`;
    default:
      throw new RangeError(`unknown style: ${JSON.stringify(style)}`);
  }
}

const W_YEAR = "(-?[0-9]{4,})";
const W_WD = "(" + WEEKDAY_NAMES.join("|") + ")";
const W_ORD = "([1-9][0-9]?)(st|nd|rd|th)";
const W_PATTERNS: ReadonlyArray<[string, RegExp]> = [
  ["day", new RegExp(`^${W_YEAR} day ([0-9]{3})$`)],
  ["quarter", new RegExp(`^the ${W_ORD} ${W_WD} of Q([1-4]) ${W_YEAR}$`)],
  ["season", new RegExp(`^the ${W_ORD} ${W_WD} of (Winter|Spring|Summer|Fall|Autumn) ${W_YEAR}$`)],
  ["year", new RegExp(`^the ${W_ORD} ${W_WD} of ${W_YEAR}$`)],
  ["week", new RegExp(`^${W_WD} of week ([1-9][0-9]?), ${W_YEAR}$`)],
  ["leap", new RegExp(`^leap ${W_WD} ${W_YEAR}$`)],
  ["moon", new RegExp(`^moon ([1-9][0-9]?), day ([1-9][0-9]?), ${W_YEAR}$`)],
];

function wordsYear(text: string, s: string): number {
  const digits = text.replace(/^-/, "");
  if ((text[0] === "-" && /^0+$/.test(digits)) || (digits.length > 4 && digits[0] === "0")) {
    throw new EMTParseError(`non-canonical week-year: ${JSON.stringify(s)}`);
  }
  if (digits.length > 10) throw new EMTParseError(`week-year is outside the supported range: ${JSON.stringify(s)}`);
  return text[0] === "-" ? -Number(digits) : Number(digits);
}

/**
 * Strict inverse of {@link words}: returns the week-year and day. Exact casing and spacing are
 * required, and the ordinal suffix must be the correct one for its number; "Autumn" is read as
 * well as "Fall". Throws {@link EMTParseError}.
 */
export function parseWords(s: string): { weekYear: number; day: number } {
  if (typeof s !== "string") throw new EMTParseError("not a string");
  for (const [kind, rx] of W_PATTERNS) {
    const m = rx.exec(s);
    if (!m) continue;
    const g = m.slice(1) as string[];
    let weekYear: number, day: number;
    if (kind === "day") {
      weekYear = wordsYear(g[0]!, s);
      day = Number(g[1]);
    } else if (kind === "moon") {
      const mo = Number(g[0]), dm = Number(g[1]);
      if (mo > 13 || dm > 28) throw new EMTParseError(`a year has 13 moons of 28 days: ${JSON.stringify(s)}`);
      weekYear = wordsYear(g[2]!, s);
      day = (mo - 1) * 28 + dm - 1;
    } else if (kind === "leap") {
      weekYear = wordsYear(g[1]!, s);
      day = 364 + WEEKDAY_NAMES.indexOf(g[0] as never);
    } else if (kind === "week") {
      weekYear = wordsYear(g[2]!, s);
      day = (Number(g[1]) - 1) * 7 + WEEKDAY_NAMES.indexOf(g[0] as never);
    } else {
      const n = Number(g[0]);
      if (ordinal(n) !== `${n}${g[1]}`) throw new EMTParseError(`wrong ordinal suffix: ${JSON.stringify(s)}`);
      const w = WEEKDAY_NAMES.indexOf(g[2] as never);
      if (kind === "year") {
        weekYear = wordsYear(g[3]!, s);
        day = (n - 1) * 7 + w;
      } else {
        const q = kind === "quarter" ? Number(g[3]) - 1 : g[3] === "Autumn" ? 3 : SEASON_NAMES.indexOf(g[3] as never);
        weekYear = wordsYear(g[4]!, s);
        if (n > 13) throw new EMTParseError(`a quarter has 13 weeks: ${JSON.stringify(s)}`);
        day = q * 91 + (n - 1) * 7 + w;
      }
    }
    if (!(day >= 0 && day < yearLength(weekYear))) {
      throw new EMTParseError(`no such day in week-year ${weekYear}: ${JSON.stringify(s)}`);
    }
    return { weekYear, day };
  }
  throw new EMTParseError(`not an Earth Metric Time date in words: ${JSON.stringify(s)}`);
}

// ---------- recurrences ----------

/**
 * Day number of the nth given weekday (1 = Monday) of a quarter (1-4). `n` is 1-13, or -1..-13
 * counting from the end (-1 is the last, the 13th). The answer does not depend on the week-year:
 * "every third Monday of the quarter" is days 014, 105, 196 and 287 every year.
 */
export function nthWeekdayOfQuarter(weekYear: number, quarterNumber: number, n: number, isoWeekday: number): number {
  int(weekYear, "weekYear");
  int(quarterNumber, "quarterNumber");
  int(n, "n");
  int(isoWeekday, "isoWeekday");
  if (quarterNumber < 1 || quarterNumber > 4 || isoWeekday < 1 || isoWeekday > 7 || n === 0 || n < -13 || n > 13) {
    throw new RangeError("out of range: quarterNumber 1-4, n 1-13 or -1..-13, isoWeekday 1-7");
  }
  const week = n > 0 ? n - 1 : 13 + n;
  return (quarterNumber - 1) * 91 + week * 7 + isoWeekday - 1;
}

/**
 * Day number of the nth given weekday (1 = Monday) of a week-year. `n` is 1-52 (1-53 in a long
 * year), or negative counting from the end. The nth weekday of the year is in ISO week n.
 */
export function nthWeekdayOfYear(weekYear: number, n: number, isoWeekday: number): number {
  int(weekYear, "weekYear");
  int(n, "n");
  int(isoWeekday, "isoWeekday");
  const weeks = yearLength(weekYear) / 7;
  if (isoWeekday < 1 || isoWeekday > 7 || n === 0 || n < -weeks || n > weeks) {
    throw new RangeError(`out of range: n 1-${weeks} or -1..-${weeks}, isoWeekday 1-7`);
  }
  const week = n > 0 ? n - 1 : weeks + n;
  return week * 7 + isoWeekday - 1;
}

/**
 * Start (00:00 UTC) of the next nth-weekday-of-the-quarter strictly after an instant, as Unix
 * nanoseconds. `n` and `isoWeekday` as in {@link nthWeekdayOfQuarter}.
 */
export function nextQuarterly(afterUnixNs: bigint, n: number, isoWeekday: number): bigint {
  if (typeof afterUnixNs !== "bigint") throw new TypeError("afterUnixNs must be a bigint");
  const y = fromUnixNs(afterUnixNs).weekYear;
  for (const yy of [y, y + 1]) {
    for (let q = 1; q <= 4; q++) {
      const t = toUnixNs(yy, nthWeekdayOfQuarter(yy, q, n, isoWeekday));
      if (t > afterUnixNs) return t;
    }
  }
  throw new Error("unreachable");
}

// ---------- ISO 8601 UTC text (exact to the nanosecond, any year) ----------

const ISO = new RegExp(
  "^([+-]?)([0-9]{4,})-([0-9]{2})-([0-9]{2})" +
  "(?:[Tt ]([0-9]{2}):([0-9]{2})(?::([0-9]{2})(?:[.,]([0-9]{1,9}))?)?" +
  "(Z|z|[+-][0-9]{2}(?::?[0-9]{2})?)?)?$",
);

/**
 * ISO 8601 / RFC 3339 date or date-time -> Unix ns, exactly (up to 9 fraction digits).
 * A missing offset means UTC; a date alone means 00:00 UTC. Leap seconds (`:60`) are not
 * representable in EMT and are rejected.
 */
export function parseIso(s: string): bigint {
  const m = typeof s === "string" ? ISO.exec(s) : null;
  if (!m || m[2]!.length > 10) throw new RangeError(`not an ISO 8601 date-time: ${JSON.stringify(s)}`);
  const y = m[1] === "-" ? -Number(m[2]) : Number(m[2]);
  const mon = Number(m[3]), d = Number(m[4]);
  if (m[1] === "-" && y === 0) throw new RangeError(`not an ISO 8601 date-time: ${JSON.stringify(s)}`);
  const days = mon >= 1 && mon <= 12 ? daysFromCivil(y, mon, d) : 0;
  const back = civilFromDays(days);
  if (mon < 1 || mon > 12 || back[0] !== y || back[1] !== mon || back[2] !== d) {
    throw new RangeError(`no such calendar date: ${JSON.stringify(s)}`);
  }
  const h = Number(m[5] ?? 0), min = Number(m[6] ?? 0), sec = Number(m[7] ?? 0);
  if (h > 23 || min > 59 || sec > 59) {
    throw new RangeError(
      `time of day out of range (leap seconds are not representable): ${JSON.stringify(s)}`);
  }
  let out = BigInt(days) * NS_PER_DAY + BigInt((h * 60 + min) * 60 + sec) * 1_000_000_000n +
    (m[8] ? BigInt(m[8].padEnd(9, "0")) : 0n);
  const off = m[9];
  if (off && off !== "Z" && off !== "z") {
    const digits = off.slice(1).replace(":", "");
    const oh = Number(digits.slice(0, 2)), om = Number(digits.slice(2) || 0);
    if (oh > 23 || om > 59) throw new RangeError(`offset out of range: ${JSON.stringify(s)}`);
    const offsetNs = BigInt((oh * 60 + om) * 60) * 1_000_000_000n;
    out -= off[0] === "+" ? offsetNs : -offsetNs;
  }
  return out;
}

/**
 * Unix ns -> `'2026-12-10T12:48:57.600000000Z'` (proleptic Gregorian, UTC, truncated).
 * `precision` is the number of fraction-of-second digits, 0-9. Years beyond 9999 are written
 * with a leading `+`.
 */
export function formatIso(unixNs: bigint, precision = 9): string {
  if (!Number.isInteger(precision)) throw new TypeError("precision must be an integer");
  if (precision < 0 || precision > 9) throw new RangeError("precision must be between 0 and 9");
  const [unixDay, rem] = splitUnixNs(unixNs);
  const [y, m, d] = civilFromDays(unixDay);
  const secs = Number(rem / 1_000_000_000n);
  const sub = (rem % 1_000_000_000n).toString().padStart(9, "0");
  const p2 = (n: number): string => String(n).padStart(2, "0");
  const ys = (y < 0 ? "-" : y > 9999 ? "+" : "") + String(Math.abs(y)).padStart(4, "0");
  return `${ys}-${p2(m)}-${p2(d)}T${p2(fdiv(secs, 3600))}:${p2(fdiv(secs, 60) % 60)}:${p2(secs % 60)}` +
    (precision ? "." + sub.slice(0, precision) : "") + "Z";
}
