// The CommonJS build: require() of every entry point, and agreement with the vectors.
const assert = require("node:assert/strict");
const { test } = require("node:test");
const { readFileSync } = require("node:fs");
const { join } = require("node:path");

const emt = require("../dist/cjs/index.js");
const vectors = JSON.parse(readFileSync(join(__dirname, "..", "..", "..", "vectors", "vectors.json"), "utf8"));

test("CommonJS: all 6576 instants and the parse cases", () => {
  let n = 0;
  for (const row of vectors.instants) {
    const t = new emt.EMT(BigInt(row.unix_ns));
    assert.strictEqual(t.stamp(9), row.stamp9);
    assert.strictEqual(t.mjd(), row.mjd5);
    assert.strictEqual(t.weekYear, row.week_year);
    assert.strictEqual(t.day, row.day);
    n++;
  }
  assert.strictEqual(n, 6576);
  for (const c of vectors.parse_ok) assert.strictEqual(emt.parse(c.input), BigInt(c.unix_ns));
  for (const s of vectors.parse_bad) assert.throws(() => emt.parse(s), emt.EMTParseError);
  assert.strictEqual(emt.ms.stamp(1796906937600, 3), "2026@346.534");
});

test("CommonJS: every entry point loads", () => {
  for (const name of ["clock-element", "temporal", "luxon", "date-fns", "dayjs", "moment", "cli"]) {
    const mod = require(`../dist/cjs/${name}.js`);
    assert.ok(Object.keys(mod).length > 0, name);
  }
  const dayjs = require("dayjs");
  dayjs.extend(require("../dist/cjs/dayjs.js").default);
  assert.strictEqual(dayjs(1796906937600).emtStamp(3), "2026@346.534");
  const moment = require("../dist/cjs/moment.js").installEMT(require("moment"));
  assert.strictEqual(moment(1796906937600).emtStamp(3), "2026@346.534");
  assert.strictEqual(require("../dist/cjs/date-fns.js").formatEMT(1796906937600, 3), "2026@346.534");
  assert.strictEqual(require("../dist/cjs/luxon.js").toDateTime(emt.EMT.parse("2026@346.534")).toISO(), "2026-12-10T12:48:57.600Z");
  assert.strictEqual(require("../dist/cjs/clock-element.js").renderClock(1796906937600, "time", 3), "534emt");
});

test("package.json exports resolve for both module systems", () => {
  const pkg = require("../package.json");
  const { existsSync } = require("node:fs");
  for (const [key, target] of Object.entries(pkg.exports)) {
    const files = typeof target === "string" ? [target]
      : [target.import.types, target.import.default, target.require.types, target.require.default];
    for (const f of files) assert.ok(existsSync(join(__dirname, "..", f)), `${key} -> ${f}`);
  }
  for (const f of Object.values(pkg.bin)) assert.ok(existsSync(join(__dirname, "..", f)));
  assert.deepStrictEqual(pkg.dependencies ?? {}, {}); // zero runtime dependencies
  assert.strictEqual(require("earthmetrictime").EMT, emt.EMT); // self-reference through "exports"
  assert.strictEqual(typeof require("earthmetrictime/clock-element").EmtClockElement, "function");
});

test("values from the ESM and CommonJS copies interoperate (no instanceof)", async () => {
  const esm = await import("../dist/esm/index.js");
  assert.notStrictEqual(esm.EMT, emt.EMT); // two copies of the class
  const a = esm.EMT.parse("2026@346.534"), b = emt.EMT.parse("2026@346.534");
  assert.ok(a.equals(b) && b.equals(a));
  assert.ok(esm.EMT.isEMT(b) && emt.EMT.isEMT(a) && !emt.EMT.isEMT({ unixNs: 0n }) && !emt.EMT.isEMT(null));
  assert.ok(a.plus(emt.Duration.DAY).equals(b.plus(esm.Duration.DAY)));
  assert.ok(esm.Duration.DAY.equals(emt.Duration.DAY) && emt.Duration.isDuration(esm.Duration.DAY));
  assert.throws(() => a.plus({ ns: 1n }), TypeError);
});
