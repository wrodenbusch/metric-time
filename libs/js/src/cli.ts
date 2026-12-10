#!/usr/bin/env node
/**
 * Command line: `npx earthmetrictime` (also installed as `emt-js`).
 *
 *     earthmetrictime                              the time now
 *     earthmetrictime now -p 5 --form all
 *     earthmetrictime convert 2026@346.534         EMT -> ISO 8601 UTC
 *     earthmetrictime convert 2026-12-10T12:48:57.6Z
 *     earthmetrictime explain 2026@346.534
 *     earthmetrictime 2026@346.534                 a bare value means convert
 *
 * This tool only reads the clock. It never sets it.
 */
import * as c from "./core.js";
import { EMT } from "./emt.js";
import { VERSION } from "./index.js";

const FORMS = ["stamp", "date", "time", "clock", "short", "mjd", "restricted", "url", "iso", "words", "display"] as const;
type Form = (typeof FORMS)[number];

const COMMANDS = ["now", "convert", "explain"];
const HELP = `usage: earthmetrictime [now|convert|explain] ...  |  earthmetrictime VALUE...  |  --version

Earth Metric Time: a decimal clock and calendar. Reads the clock; never sets it.

  now [-p N] [--form ${FORMS.join("|")}|all] [--json]
        the current time (default command)
  convert [-p N] VALUE...
        EMT stamp / day count -> ISO 8601 UTC; ISO 8601 or unix:SECONDS -> EMT
        (the default when the first argument is a value)
  explain VALUE
        break a stamp down field by field
`;

/** ISO 8601 UTC with exactly the digits needed (or a fixed number when asked). */
function iso(t: EMT, precision?: number): string {
  if (precision !== undefined) return t.toIso(Math.min(precision, 9));
  const text = t.toIso(9).slice(0, -1).replace(/0+$/, "").replace(/\.$/, "");
  return text + "Z";
}

function form(t: EMT, name: Form, precision?: number): string {
  switch (name) {
    case "date": return t.date();
    case "words": return t.words();
    case "display": return t.words("display");
    case "iso": return iso(t, precision);
    case "time": return precision === undefined ? t.time() : t.time(Math.max(precision, 3));
    case "clock": return precision === undefined ? t.clock() : t.clock(Math.max(precision, 1));
    default: return precision === undefined ? t[name]() : t[name](precision);
  }
}

function hms(nsOfDay: bigint): string {
  const secs = Number(nsOfDay / 1_000_000_000n);
  const p2 = (n: number): string => String(n).padStart(2, "0");
  const frac = (nsOfDay % 1_000_000_000n).toString().padStart(9, "0").replace(/0+$/, "");
  return `${p2(Math.floor(secs / 3600))}:${p2(Math.floor(secs / 60) % 60)}:${p2(secs % 60)}` +
    (frac ? "." + frac : "");
}

type Kind = "emt" | "iso" | "unix";

function read(text: string): { kind: Kind; t: EMT; digits: number | undefined } {
  try {
    const ns = c.parseUrl(text);
    const m = /\.([0-9]+)$/.exec(text);
    return { kind: "emt", t: new EMT(ns), digits: m ? m[1]!.length : 0 };
  } catch (e) {
    // well-formed EMT text naming something that does not exist (2025@364): say why
    if (/^-?[0-9]{4,}(?:@|emt|%40)[0-9]{3}(?:\.[0-9]+)?$|^(?:mjd|MJD ?)-?[0-9]/.test(text)) throw e;
  }
  const u = /^unix:(-?)([0-9]+)(?:\.([0-9]{1,9}))?$/.exec(text);
  if (u) {
    const ns = BigInt(u[2]!) * 1_000_000_000n + BigInt((u[3] ?? "").padEnd(9, "0"));
    return { kind: "unix", t: new EMT(u[1] ? -ns : ns), digits: undefined };
  }
  try {
    return { kind: "iso", t: new EMT(c.parseIso(text)), digits: undefined };
  } catch {
    throw new RangeError(
      `cannot read ${JSON.stringify(text)}: expected an EMT stamp (2026@346.534), a day count ` +
      "(mjd61384.534), ISO 8601 (2026-12-10T12:48:57Z) or unix:SECONDS");
  }
}

function timeAlone(text: string): bigint | undefined {
  try { return c.parseTime(text); } catch { return undefined; }
}

export function convert(text: string, precision?: number): string {
  const tod = timeAlone(text);
  if (tod !== undefined) return hms(tod) + " UTC";
  const { kind, t } = read(text);
  return kind === "emt" ? iso(t, precision) : t.stamp(precision ?? 5);
}

/** A plain-English breakdown of a stamp, day count, time alone or ISO 8601 instant. */
export function explain(text: string): string {
  const tod = timeAlone(text);
  if (tod !== undefined) {
    const given = text.replace(/[^0-9]/g, "").length;
    const width = c.NS_PER_DAY / 10n ** BigInt(given);
    return [
      text,
      "  a time alone: no date, the same everywhere on Earth",
      `  millidays   ${tod / c.NS_PER_MILLIDAY} of 1000 (${c.formatDuration(tod, "d", Math.max(given, 3))} into the UTC day)`,
      tod + width < c.NS_PER_DAY
        ? `  UTC         ${hms(tod)} <= t < ${hms(tod + width)}`
        : `  UTC         from ${hms(tod)} to the end of the day`,
    ].join("\n");
  }
  const { kind, t, digits } = read(text);
  const f = t.fields;
  const gregorianYear = Number(t.toIso(0).replace(/^([+-]?[0-9]+)-.*$/, "$1"));
  const lines = [text];
  lines.push(`  week-year   ${f.weekYear}  (${t.yearLength} days: ${f.longYear ? "long, has a leap week" : "short"})`);
  lines.push(`  day         ${f.day}  (days count from 0; last day is ${t.yearLength - 1})`);
  lines.push(`  weekday     ${t.weekdayName}  (ISO weekday ${t.isoWeekday}; the 0-based field weekday is ${f.weekday})`);
  lines.push(`  week        week ${t.isoWeek}  (the ISO week; the 0-based field week is ${f.week})`);
  lines.push("  quarter     " + (f.leapWeek
    ? "none: this is the leap week (the 0-based field quarter is 4)"
    : `Q${t.quarterNumber}, week ${t.weekOfQuarter} of the quarter  (the 0-based field quarter is ${f.quarter})`));
  lines.push(`  in words    ${t.words()}  ·  ${t.words("week")}`);
  lines.push(`  said        ${t.spoken()}`);
  lines.push(`  time        ${t.time(Math.max(digits || 3, 3))}  (${c.formatDuration(f.nsOfDay, "d", Math.max(digits || 5, 3))} of the UTC day elapsed)`);
  if (kind === "emt") {
    const d = digits ?? 0;
    const width = c.NS_PER_DAY / 10n ** BigInt(d);
    const unit = d === 0 ? "the whole day" : d === 3 ? "one milliday, 86.4 s" : d === 5 ? "0.864 s" : `1e-${d} day`;
    lines.push(`  names       ${iso(t)} <= t < ${iso(new EMT(t.unixNs + width))}  (${unit})`);
  } else {
    lines.push(`  stamp       ${t.stamp(5)}   (to 9 digits: ${t.stamp(9)})`);
  }
  lines.push(`  UTC         ${iso(t)}`);
  const shown = digits ?? 5;
  lines.push(`  day count   ${t.mjd(shown)}`);
  lines.push(`  unix_ns     ${t.unixNs}`);
  lines.push(`  other forms ${t.restricted(shown)}   ${t.url(shown)}   ${t.short(shown)} (display only)`);
  if (gregorianYear !== f.weekYear) {
    lines.push(`  NOTE        the Gregorian year here is ${gregorianYear}, the week-year is ${f.weekYear}: ` +
      "never copy the year number between calendars");
  }
  return lines.join("\n");
}

interface Io {
  out(line: string): void;
  err(line: string): void;
}

/** Runs the CLI; returns the exit status. */
export function main(argv: readonly string[], io: Io = { out: (s) => console.log(s), err: (s) => console.error(s) }): number {
  const args = [...argv];
  if (args[0] === "--version" || args[0] === "-V") { io.out(VERSION); return 0; }
  let command = "now";
  if (args[0] && !args[0].startsWith("-")) command = COMMANDS.includes(args[0]) ? args.shift()! : "convert";
  let precision: number | undefined;
  let formName: Form | "all" = "stamp";
  let json = false;
  const values: string[] = [];
  for (let i = 0; i < args.length; i++) {
    const a = args[i]!;
    if (a === "-h" || a === "--help") { io.out(HELP); return 0; }
    if (a === "-p" || a === "--precision") {
      const n = args[++i] ?? "";
      if (!/^[0-9]{1,2}$/.test(n) || Number(n) > c.MAX_FRACTION_DIGITS) {
        io.err("earthmetrictime: precision must be between 0 and 18");
        return 2;
      }
      precision = Number(n);
    } else if (a === "--form") {
      const v = args[++i] ?? "";
      if (v !== "all" && !(FORMS as readonly string[]).includes(v)) {
        io.err(`earthmetrictime: --form must be one of ${FORMS.join(", ")}, all`);
        return 2;
      }
      formName = v as Form | "all";
    } else if (a === "--json") {
      json = true;
    } else if (a === "--") {
      values.push(...args.slice(i + 1));
      break;
    } else {
      values.push(a);
    }
  }
  try {
    if (command === "now" && values.length === 0) {
      const t = EMT.now();
      const all = Object.fromEntries(FORMS.map((name) => [name, form(t, name, precision)]));
      if (json) {
        const f = t.fields;
        io.out(JSON.stringify({ unixNs: t.unixNs.toString(), ...f, nsOfDay: f.nsOfDay.toString(), ...t.labels, ...all }));
      } else if (formName === "all") {
        for (const [name, text] of Object.entries(all)) io.out(name.padEnd(11) + text);
      } else {
        io.out(form(t, formName, precision));
      }
      return 0;
    }
    if (command === "convert" && values.length > 0) {
      let status = 0;
      for (const v of values) {
        try {
          io.out(convert(v, precision));
        } catch (e) {
          io.err(`earthmetrictime: ${(e as Error).message}`);
          status = 2;
        }
      }
      return status;
    }
    if (command === "explain" && values.length === 1) {
      io.out(explain(values[0]!));
      return 0;
    }
  } catch (e) {
    io.err(`earthmetrictime: ${(e as Error).message}`);
    return 2;
  }
  io.err(HELP);
  return 2;
}

declare const require: { main?: unknown } | undefined;
declare const module: unknown;
declare const process: { argv: string[]; exitCode?: number };

// Run only when executed as the program (this file is built as CommonJS for the bin entry).
if (typeof require !== "undefined" && typeof module !== "undefined" && require.main === module) {
  process.exitCode = main(process.argv.slice(2));
}
