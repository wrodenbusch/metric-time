/**
 * `EMTFormat`: a formatter object shaped like `Intl.DateTimeFormat`, for code that already
 * passes one around.
 *
 *     const fmt = new EMTFormat({ form: "stamp", precision: 3 });
 *     fmt.format(new Date());              // '2026@346.534'
 *     fmt.formatToParts(new Date());       // [{ type: "weekYear", value: "2026" }, ...]
 *     dates.map(fmt.format);               // `format` is bound, as in Intl
 *
 * The constructor also accepts (and ignores) a leading locales argument, so
 * `new EMTFormat("en-GB", options)` works where `new Intl.DateTimeFormat("en-GB", options)`
 * did. Output never depends on locale or time zone: the decimal marker is always a full stop
 * and the digits are always ASCII (SPEC section 3).
 */
import { EMT } from "./emt.js";
import * as c from "./core.js";
import * as fast from "./ms.js";

export const FORMAT_FORMS = [
  "stamp", "date", "time", "clock", "short", "mjd", "restricted", "url", "spoken",
] as const;
export type FormatForm = (typeof FORMAT_FORMS)[number];

export interface EMTFormatOptions {
  /** Which written form. Default `"stamp"`. */
  form?: FormatForm;
  /** Fraction digits (for `time`: total digits, at least 3). Default 3; ignored by `date`, `spoken`. */
  precision?: number;
}

export interface ResolvedEMTFormatOptions {
  locale: "und";
  calendar: "emt";
  numberingSystem: "latn";
  timeZone: "UTC";
  form: FormatForm;
  precision: number;
}

export type EMTFormatPartType =
  | "weekYear" | "day" | "millidays" | "fraction" | "mjdDay" | "literal" | "spoken";

export interface EMTFormatPart {
  type: EMTFormatPartType;
  value: string;
}

/** What `format` accepts: a `Date`, integer milliseconds, an `EMT`, or nothing (now). */
export type Formattable = Date | number | EMT | undefined;

function instant(value: Formattable): { ms: number } | { ns: bigint } {
  if (value === undefined) return { ms: Date.now() };
  if (EMT.isEMT(value)) return { ns: value.unixNs };
  if (typeof value === "number") return { ms: value };
  const t = typeof (value as Date)?.getTime === "function" ? (value as Date).getTime() : NaN;
  if (!Number.isFinite(t)) throw new RangeError("Invalid time value");
  return { ms: t };
}

export class EMTFormat {
  readonly #form: FormatForm;
  readonly #precision: number;
  /** Bound, like `Intl.DateTimeFormat.prototype.format`: safe to pass to `array.map`. */
  readonly format: (value?: Formattable) => string;

  constructor(options?: EMTFormatOptions);
  constructor(locales: string | readonly string[] | undefined, options?: EMTFormatOptions);
  constructor(a?: string | readonly string[] | EMTFormatOptions, b?: EMTFormatOptions) {
    const options: EMTFormatOptions =
      (typeof a === "object" && a !== null && !Array.isArray(a) ? (a as EMTFormatOptions) : b) ?? {};
    const form = options.form ?? "stamp";
    if (!(FORMAT_FORMS as readonly string[]).includes(form)) {
      throw new RangeError(`form must be one of ${FORMAT_FORMS.join(", ")}`);
    }
    const lowest = form === "time" ? 3 : form === "clock" ? 1 : 0;
    const precision = c.checkPrecision(options.precision ?? 3, lowest);
    this.#form = form;
    this.#precision = form === "date" || form === "spoken" ? 0 : precision;
    this.format = (value?: Formattable): string => this.#render(value);
  }

  #render(value: Formattable): string {
    const t = instant(value);
    const p = this.#precision;
    if ("ms" in t) {
      switch (this.#form) {
        case "date": return fast.date(t.ms);
        case "time": return fast.time(t.ms, p);
        case "clock": return fast.clock(t.ms, p);
        case "short": return fast.short(t.ms, p);
        case "mjd": return fast.mjd(t.ms, p);
        case "restricted": return fast.restricted(t.ms, p);
        case "url": return fast.url(t.ms, p);
        case "spoken": return fast.spoken(t.ms);
        default: return fast.stamp(t.ms, p);
      }
    }
    switch (this.#form) {
      case "date": return c.formatDate(t.ns);
      case "time": return c.formatTime(t.ns, p);
      case "clock": return c.formatClock(t.ns, p);
      case "short": return c.formatShort(t.ns, p);
      case "mjd": return c.formatMjd(t.ns, p);
      case "restricted": return c.formatRestricted(t.ns, p);
      case "url": return c.formatUrl(t.ns, p);
      case "spoken": return c.spoken(Number(c.floorMod(t.ns, c.NS_PER_DAY) / c.NS_PER_MILLIDAY));
      default: return c.formatStamp(t.ns, p);
    }
  }

  /** The text split into typed parts; joining the values gives `format()` exactly. */
  formatToParts(value?: Formattable): EMTFormatPart[] {
    const text = this.#render(value);
    const part = (type: EMTFormatPartType, v: string | undefined): EMTFormatPart[] =>
      v === undefined || v === "" ? [] : [{ type, value: v }];
    let m: RegExpExecArray | null;
    switch (this.#form) {
      case "spoken":
        return [{ type: "spoken", value: text }];
      case "time":
        m = /^([0-9]{3})(?:(\.)([0-9]+))?(emt)$/.exec(text)!;
        return [...part("millidays", m[1]), ...part("literal", m[2]), ...part("fraction", m[3]), ...part("literal", m[4])];
      case "clock":
        return [{ type: "literal", value: "." }, { type: "fraction", value: text.slice(1) }];
      case "mjd":
        m = /^(mjd)(-?[0-9]+)(?:(\.)([0-9]+))?$/.exec(text)!;
        return [...part("literal", m[1]), ...part("mjdDay", m[2]), ...part("literal", m[3]), ...part("fraction", m[4])];
      case "short":
        m = /^(@)([0-9]{3})(?:(\.)([0-9]+))?$/.exec(text)!;
        return [...part("literal", m[1]), ...part("day", m[2]), ...part("literal", m[3]), ...part("fraction", m[4])];
      default:
        m = /^(-?[0-9]+)(@|emt|%40)([0-9]{3})(?:(\.)([0-9]+))?$/.exec(text)!;
        return [...part("weekYear", m[1]), ...part("literal", m[2]), ...part("day", m[3]),
          ...part("literal", m[4]), ...part("fraction", m[5])];
    }
  }

  /** `'2026@346.534 – 2026@347.100'` (an en dash with spaces); one value if both read the same. */
  formatRange(start: Formattable, end: Formattable): string {
    const a = this.#render(start), b = this.#render(end);
    return a === b ? a : `${a} – ${b}`;
  }

  resolvedOptions(): ResolvedEMTFormatOptions {
    return {
      locale: "und", calendar: "emt", numberingSystem: "latn", timeZone: "UTC",
      form: this.#form, precision: this.#precision,
    };
  }

  /** Every locale is "supported": the output is the same in all of them. */
  static supportedLocalesOf(locales?: string | readonly string[]): string[] {
    return locales === undefined ? [] : typeof locales === "string" ? [locales] : [...locales];
  }

  get [Symbol.toStringTag](): string {
    return "EMTFormat";
  }
}
