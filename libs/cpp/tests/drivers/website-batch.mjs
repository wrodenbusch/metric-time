// Batch-protocol driver for the website's JavaScript core (assets/emt.js in the site
// repository; read-only, loaded from its path). See PROTOCOL.md.
// Usage: node website-batch.mjs [/path/to/emt.js]   (default /home/will/emt/assets/emt.js, or $EMT_SITE_JS)
import { createInterface } from "node:readline";
import { pathToFileURL } from "node:url";
const path = process.argv[2] ?? process.env.EMT_SITE_JS ?? "/home/will/emt/assets/emt.js";
const E = await import(pathToFileURL(path).href);

// The site core has no separate date formatter; its documented date form is formatStamp(ns, 0).
const FORMS = { stamp: E.formatStamp, restricted: E.formatRestricted, url: E.formatUrl, short: E.formatShort,
  time: E.formatTime, clock: E.formatClock, mjd: E.formatMjd };

function answer(f) {
  switch (f[0]) {
    case "format":
      if (f[1] === "date") return E.formatStamp(BigInt(f[3]), 0);
      if (!FORMS[f[1]]) throw new Error("form");
      return FORMS[f[1]](BigInt(f[3]), Number(f[2]));
    case "parse": return E.parse(f[1]);
    case "parseurl": return E.parseUrl(f[1]);
    case "time": return E.parseTime(f[1]);
    case "fields": {
      const x = E.fromUnixNs(BigInt(f[1]));
      return [x.weekYear, x.day, x.nsOfDay, x.weekday, x.week, x.quarter, x.leapWeek ? 1 : 0, x.longYear ? 1 : 0, x.mjdDay].join(" ");
    }
    case "duration": return E.formatDuration(BigInt(f[3]), f[1], Number(f[2]));
    case "parseduration": return E.parseDuration(f[1]);
    case "spoken": return E.spoken(Number(f[1]));
    case "plusyears": {
      const x = E.fromUnixNs(BigInt(f[1]));
      const r = E.plusYears(x.weekYear, x.day, Number(f[2]), f[3]);
      return E.toUnixNs(r.weekYear, r.day, x.nsOfDay);
    }
    case "yearinfo": return `${E.yearStart(BigInt(f[1]))} ${E.yearLength(BigInt(f[1]))}`;
    case "fromfields": return E.toUnixNs(BigInt(f[1]), Number(f[2]), BigInt(f[3]));
    case "native": // ns -> Date -> ns, through the site core's toDate / fromDate
      return E.formatStamp(E.fromDate(E.toDate(BigInt(f[1]))), 18);
  }
  throw new Error("op");
}

const out = [];
for await (const line of createInterface({ input: process.stdin, crlfDelay: Infinity })) {
  try { out.push(String(answer(line.split("\t")))); } catch { out.push("ERR"); }
}
process.stdout.write(out.length ? out.join("\n") + "\n" : "");
