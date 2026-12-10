// The command line: in-process, and as the built bin script.
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { join } from "node:path";
import { test } from "node:test";
import { EMT } from "../dist/esm/index.js";
import { explain, main } from "../dist/esm/cli.js";
import { pkgRoot } from "./helpers.mjs";

function run(...argv) {
  const out = [], err = [];
  const code = main(argv, { out: (s) => out.push(s), err: (s) => err.push(s) });
  return { code, out, err: err.join("\n") };
}

test("now", () => {
  let r = run();
  assert.strictEqual(r.code, 0);
  assert.ok(Math.abs(Number(EMT.parse(r.out[0]).since(EMT.now()).ns)) < 5e9);
  r = run("now", "-p", "3", "--form", "time");
  assert.match(r.out[0], /^[0-9]{3}emt$/);
  r = run("now", "--form", "all");
  assert.deepStrictEqual(r.out.map((l) => l.split(/\s+/)[0]),
    ["stamp", "date", "time", "clock", "short", "mjd", "restricted", "url", "iso"]);
  r = run("now", "--json");
  const data = JSON.parse(r.out[0]);
  assert.strictEqual(new EMT(BigInt(data.unixNs)).stamp(), data.stamp);
  assert.ok("weekYear" in data && !("year" in data));
  assert.strictEqual(run("now", "-p", "19").code, 2);
  assert.strictEqual(run("now", "--form", "year").code, 2);
  assert.strictEqual(run("--help").code, 0);
  assert.strictEqual(run("frobnicate").code, 2);
});

test("convert, both directions", () => {
  let r = run("convert", "2026@346.534", "2026-12-10T12:48:57.6Z", "unix:1796906937.6", "mjd61384.534",
    "2026%40346.534", "2026emt346.534", "534emt", "2027-01-01");
  assert.strictEqual(r.code, 0);
  assert.deepStrictEqual(r.out, ["2026-12-10T12:48:57.6Z", "2026@346.53400", "2026@346.53400",
    "2026-12-10T12:48:57.6Z", "2026-12-10T12:48:57.6Z", "2026-12-10T12:48:57.6Z", "12:48:57.6 UTC",
    "2026@368.00000"]);
  r = run("convert", "-p", "3", "2026-12-10T12:48:57.6Z", "2026@346");
  assert.deepStrictEqual(r.out, ["2026@346.534", "2026-12-10T00:00:00.000Z"]);
  r = run("convert", "2025@364", "2026@346");
  assert.strictEqual(r.code, 2);
  assert.deepStrictEqual(r.out, ["2026-12-10T00:00:00Z"]);
  assert.match(r.err, /cannot read "2025@364"/);
});

test("explain", () => {
  const text = explain("2026@346.534");
  for (const part of ["said        five thirty-four E M T", "week-year   2026", "day         346", "3 = Thursday", "mjd61384.534",
    "2026-12-10T12:48:57.6Z <= t < 2026-12-10T12:50:24Z"]) assert.ok(text.includes(part), part);
  assert.ok(!text.includes("NOTE"));
  const newYear = explain("2027-01-01T00:00:00Z");
  assert.ok(newYear.includes("week-year   2026") && newYear.includes("leap week"));
  assert.ok(newYear.includes("Gregorian year here is 2027, the week-year is 2026"));
  assert.ok(explain("534.12emt").includes("12:49:07.968 <= t < 12:49:08.832"));
  assert.ok(explain("999emt").includes("end of the day"));
  const r = run("explain", "nonsense");
  assert.strictEqual(r.code, 2);
  assert.match(r.err, /cannot read/);
});

test("the bin script runs under node", () => {
  const bin = join(pkgRoot, "dist", "cjs", "cli.js");
  assert.strictEqual(execFileSync(process.execPath, [bin, "convert", "2026@346.534"], { encoding: "utf8" }),
    "2026-12-10T12:48:57.6Z\n");
  const bad = spawnSync(process.execPath, [bin, "convert", "nope"], { encoding: "utf8" });
  assert.strictEqual(bad.status, 2);
  assert.match(bad.stderr, /cannot read/);
  assert.match(execFileSync(process.execPath, [bin], { encoding: "utf8" }), /^[0-9]{4}@[0-9]{3}\.[0-9]{5}\n$/);
});
