#!/usr/bin/env node
// Answers the batch protocol shared by every implementation's command-line tool (one
// tab-separated request per line on stdin, "ERR" for any error), for the cross-language check.
import { readFileSync } from "node:fs";
import { load } from "./emt.mjs";

const emt = await load();
const int = (s) => {
  if (!/^-?[0-9]+$/.test(s)) throw new Error("not an integer");
  return BigInt(s);
};
const INT64_MIN = -(1n << 63n), INT64_MAX = (1n << 63n) - 1n;

function request(line) {
  const p = line.split("\t");
  switch (p.length === 0 ? "" : `${p[0]}/${p.length}`) {
    case "format/4":
      return emt.format(int(p[3]), { form: p[1], precision: Number(int(p[2])) });
    case "parse/2":
      return String(emt.parse(p[1]));
    case "parseurl/2":
      return String(emt.parseUrl(p[1]));
    case "time/2":
      return String(emt.parseTime(p[1]));
    case "fields/2": {
      const f = emt.fields(int(p[1]));
      return [f.weekYear, f.day, f.nsOfDay, f.weekday, f.week, f.quarter, +f.leapWeek, +f.longYear, f.mjdDay].join(" ");
    }
    case "duration/4":
      return emt.formatDuration(int(p[3]), { unit: p[1], precision: Number(int(p[2])) });
    case "parseduration/2": {
      const ns = emt.parseDuration(p[1]); // the shared protocol answers in int64 nanoseconds
      if (ns < INT64_MIN || ns > INT64_MAX) throw new Error("beyond int64");
      return String(ns);
    }
    case "spoken/2":
      return emt.spoken(Number(int(p[1])));
    case "plusyears/4":
      if (p[3] !== "clamp" && p[3] !== "error") throw new Error("mode");
      return String(emt.plusYears(int(p[1]), Number(int(p[2])), { strict: p[3] === "error" }));
    case "words/4":
      return emt.wordsOfDay(Number(int(p[2])), Number(int(p[3])), { style: p[1] });
    case "durationwords/5":
      return emt.durationWords(int(p[4]), { unit: p[1] === "µd" ? "ud" : p[1], style: p[2], precision: Number(int(p[3])) });
    case "parsedurationwords/2":
      return String(emt.parseDurationWords(p[1]));
    case "parsewords/2": {
      const w = emt.parseWords(p[1]);
      return `${w.weekYear} ${w.day}`;
    }
    case "nthquarter/5":
      return String(emt.nthWeekdayOfQuarter(Number(int(p[1])), Number(int(p[2])), Number(int(p[3])), Number(int(p[4]))));
    case "nthyear/4":
      return String(emt.nthWeekdayOfYear(Number(int(p[1])), Number(int(p[2])), Number(int(p[3]))));
    case "nextquarterly/4":
      return String(emt.nextQuarterly(int(p[1]), Number(int(p[2])), Number(int(p[3]))));
  }
  throw new Error("bad request");
}

const lines = readFileSync(0, "utf8").split("\n");
if (lines.at(-1) === "") lines.pop();
const out = lines.map((line) => {
  try {
    return request(line);
  } catch {
    return "ERR";
  }
});
process.stdout.write(out.join("\n") + "\n");
