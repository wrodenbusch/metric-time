// Batch-protocol driver for the millisecond fast path of libs/js (`ms.*`, plain numbers; the
// path the clock element and the website use). It takes integer milliseconds in Date's range,
// so an instant that is not a whole millisecond, or is outside +-8.64e15 ms, is UNSUPPORTED;
// so is every operation the ms path does not have. Run with bun.
import { createInterface } from "node:readline";
const here = new URL(".", import.meta.url).pathname;
const { ms } = await import(process.argv[2] ?? here + "../../../js/src/index.ts");

class Unsupported extends Error {}
function toMs(text) {
  const ns = BigInt(text);
  if (ns % 1_000_000n !== 0n) throw new Unsupported();
  const v = ns / 1_000_000n;
  if (v > 8_640_000_000_000_000n || v < -8_640_000_000_000_000n) throw new Unsupported();
  return Number(v);
}

const FORMS = { stamp: ms.stamp, restricted: ms.restricted, url: ms.url, short: ms.short, time: ms.time,
  clock: ms.clock, mjd: ms.mjd };

function answer(f) {
  switch (f[0]) {
    case "format": {
      const t = toMs(f[3]);
      if (f[1] === "date") return ms.date(t);
      if (!FORMS[f[1]]) throw new Error("form");
      return FORMS[f[1]](t, Number(f[2]));
    }
    case "fields": {
      const x = ms.fields(toMs(f[1]));
      return [x.weekYear, x.day, BigInt(x.msOfDay) * 1_000_000n, x.weekday, x.week, x.quarter,
        x.leapWeek ? 1 : 0, x.longYear ? 1 : 0, x.mjdDay].join(" ");
    }
  }
  throw new Unsupported();
}

const out = [];
for await (const line of createInterface({ input: process.stdin, crlfDelay: Infinity })) {
  try { out.push(String(answer(line.split("\t")))); }
  catch (e) { out.push(e instanceof Unsupported ? "UNSUPPORTED" : "ERR"); }
}
process.stdout.write(out.length ? out.join("\n") + "\n" : "");
