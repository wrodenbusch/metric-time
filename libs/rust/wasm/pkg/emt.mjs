// Earth Metric Time for JavaScript, running the Rust core compiled to WebAssembly.
//
//   import { load } from "./emt.mjs";
//   const emt = await load();                    // Node, Deno, Bun and browsers
//   emt.parse("2026@346.534")                    // 1796906937600000000n  (Unix nanoseconds, a BigInt)
//   emt.format(1796906937600000000n)             // "2026@346.53400"
//   emt.format(ns, { form: "time", precision: 3 })   // "534emt"
//   emt.fields(ns).weekYear                      // 2026   (the ISO week-year, NOT the Gregorian year)
//   emt.fromDate(new Date())                     // Date -> BigInt nanoseconds; emt.toDate(ns) back
//
// Instants are BigInt nanoseconds since the Unix epoch: a JavaScript number cannot hold
// them (2^53 ns is 104 days). Errors are thrown as EmtError with a `code` of "syntax",
// "range", "precision", "no_such_day" or "argument".
//
// This is a second, independent implementation for the web: the same Rust code that
// passes the shared vectors natively, not a port.

const FORMS = { stamp: 0, date: 1, restricted: 2, url: 3, short: 4, time: 5, clock: 6, mjd: 7 };
const UNITS = { d: 0, md: 1, ud: 2 };
const CODES = { "-1": "syntax", "-2": "range", "-3": "precision", "-4": "no_such_day", "-5": "argument" };
const SCRATCH = 256;

export class EmtError extends Error {
  constructor(code, what) {
    super(`Earth Metric Time: ${code} error${what === undefined ? "" : ` for ${JSON.stringify(what)}`}`);
    this.name = "EmtError";
    this.code = code;
  }
}

function bigint(value, name) {
  if (typeof value !== "bigint") throw new TypeError(`${name} must be a BigInt (nanoseconds do not fit a number)`);
  if (value < -(1n << 127n) || value >= 1n << 127n) throw new EmtError("range", String(value));
  return value;
}

function small(value, name) {
  if (!Number.isInteger(value) || value < 0 || value > 0xffffffff) throw new EmtError("argument", `${name}=${value}`);
  return value;
}

/** Wraps an instantiated module. Most callers want `load()` instead. */
export function wrap(instance) {
  const x = instance.exports;
  const base = x.emt_buf();
  const bytes = () => new Uint8Array(x.memory.buffer, base, SCRATCH);
  const view = () => new DataView(x.memory.buffer, base, SCRATCH);
  const encoder = new TextEncoder();
  const decoder = new TextDecoder();

  const check = (status, what) => {
    if (status < 0) throw new EmtError(CODES[status] ?? "argument", what);
    return status;
  };
  const halves = (ns) => [BigInt.asUintN(64, ns), BigInt.asIntN(64, ns >> 64n)];
  const readText = (len) => decoder.decode(bytes().subarray(0, len));
  const readI128 = (offset = 0) => (view().getBigInt64(offset + 8, true) << 64n) | view().getBigUint64(offset, true);
  // Writes a string into the scratch buffer; anything too long cannot be valid.
  const writeText = (s) => {
    if (typeof s !== "string") throw new TypeError("expected a string");
    const utf8 = encoder.encode(s);
    if (utf8.length > SCRATCH) throw new EmtError("syntax", s);
    bytes().set(utf8);
    return utf8.length;
  };

  const api = {
    /** Parses a stamp, restricted form or `mjd` day count; returns Unix nanoseconds (BigInt). Strict. */
    parse(s) {
      check(x.emt_parse(writeText(s), 0), s);
      return readI128();
    },
    /** `parse` that also accepts the URL spelling `2026%40346.534`. */
    parseUrl(s) {
      check(x.emt_parse(writeText(s), 1), s);
      return readI128();
    },
    /** Parses a time alone (`534emt`, `534 EMT`); returns nanoseconds of the day (BigInt). */
    parseTime(s) {
      check(x.emt_parse_time(writeText(s)), s);
      return readI128();
    },
    /** Whether `s` is a valid stamp in the `@` form. A stamp is not an e-mail address: check this first. */
    isStamp(s) {
      if (typeof s !== "string" || !s.includes("@")) return false;
      try {
        api.parse(s);
        return true;
      } catch {
        return false;
      }
    },
    /**
     * Formats an instant. `form`: stamp (default), date, restricted, url, short, time,
     * clock, mjd. `precision`: fraction digits, default 5 (3 for short, time and clock).
     * Fractions are truncated, never rounded.
     */
    format(ns, { form = "stamp", precision } = {}) {
      if (!(form in FORMS)) throw new EmtError("argument", form);
      const p = precision ?? (form === "short" || form === "time" || form === "clock" ? 3 : 5);
      const [lo, hi] = halves(bigint(ns, "ns"));
      return readText(check(x.emt_format(lo, hi, FORMS[form], small(p, "precision")), String(ns)));
    },
    /** Every field. `weekYear` is the ISO week-numbering year, not the Gregorian year; counts start at 0. */
    fields(ns) {
      const [lo, hi] = halves(bigint(ns, "ns"));
      check(x.emt_fields(lo, hi), String(ns));
      const v = view();
      const at = (k) => v.getBigInt64(k * 8, true);
      return {
        weekYear: Number(at(0)),
        day: Number(at(1)),
        nsOfDay: at(2),
        weekday: Number(at(3)),
        week: Number(at(4)),
        quarter: Number(at(5)),
        leapWeek: at(6) !== 0n,
        longYear: at(7) !== 0n,
        mjdDay: Number(at(8)),
      };
    },
    /** The same day number `years` week-years on; a leap-week day clamps to day 363 unless `strict`. */
    plusYears(ns, years, { strict = false } = {}) {
      if (!Number.isInteger(years)) throw new EmtError("argument", `years=${years}`);
      const [lo, hi] = halves(bigint(ns, "ns"));
      check(x.emt_plus_years(lo, hi, BigInt(years), strict ? 1 : 0), String(ns));
      return readI128();
    },
    /** Writes a duration in nanoseconds (BigInt) as `0.062d`, `62.5md` or `62500ud`. */
    formatDuration(ns, { unit = "d", precision = 3 } = {}) {
      if (!(unit in UNITS)) throw new EmtError("argument", unit);
      const [lo, hi] = halves(bigint(ns, "ns"));
      return readText(check(x.emt_format_duration(lo, hi, UNITS[unit], small(precision, "precision")), String(ns)));
    },
    /** Parses `62.5md`, `0.0625d`, `10ud`; returns signed nanoseconds (BigInt). */
    parseDuration(s) {
      check(x.emt_parse_duration(writeText(s)), s);
      return readI128();
    },
    /** The spoken English form of 0-999 millidays: "five thirty-four E M T". */
    spoken(millidays) {
      if (!Number.isInteger(millidays) || millidays < 0) throw new EmtError("range", millidays);
      return readText(check(x.emt_spoken(Math.min(millidays, 0xffffffff)), millidays));
    },
    /** A JavaScript Date (milliseconds) as Unix nanoseconds. Exact. */
    fromDate(date) {
      const ms = date.getTime();
      if (!Number.isFinite(ms)) throw new EmtError("range", "Invalid Date");
      return BigInt(ms) * 1000000n;
    },
    /** Unix nanoseconds as a Date, floored to the millisecond. */
    toDate(ns) {
      const n = bigint(ns, "ns");
      const ms = (n - (((n % 1000000n) + 1000000n) % 1000000n)) / 1000000n; // floor, also before 1970
      const date = new Date(Number(ms));
      if (Number.isNaN(date.getTime())) throw new EmtError("range", String(ns));
      return date;
    },
    /** The current instant. Date.now() has millisecond resolution. */
    now() {
      return BigInt(Date.now()) * 1000000n;
    },
  };
  x.emt_range();
  api.MIN = readI128(0);
  api.MAX = readI128(16);
  return Object.freeze(api);
}

/**
 * Loads the WebAssembly module that sits next to this file and returns the API.
 * Pass a URL, a Response, or the module's bytes to load it from somewhere else.
 */
export async function load(source = new URL("./emt.wasm", import.meta.url)) {
  let bytes;
  if (source instanceof ArrayBuffer || ArrayBuffer.isView(source)) {
    bytes = source;
  } else if (typeof Response !== "undefined" && source instanceof Response) {
    bytes = await source.arrayBuffer();
  } else if (source.protocol === "file:") {
    const { readFile } = await import("node:fs/promises");
    bytes = await readFile(source);
  } else {
    bytes = await (await fetch(source)).arrayBuffer();
  }
  const { instance } = await WebAssembly.instantiate(bytes, {});
  return wrap(instance);
}
