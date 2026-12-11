// SPEC section 5.3: every case in vectors/vectors.json through the bigint core, the EMT class,
// and (at millisecond resolution) the fast number path.
import assert from "node:assert/strict";
import { test } from "node:test";
import * as emt from "../dist/esm/index.js";
import { vectors, NS_PER_DAY } from "./helpers.mjs";

const { EMT, Duration, ms } = emt;
const CAL = [["week_year", "weekYear"], ["day", "day"], ["weekday", "weekday"], ["week", "week"],
  ["quarter", "quarter"], ["leap_week", "leapWeek"], ["long_year", "longYear"], ["mjd_day", "mjdDay"]];

test("instants: all 6576 rows, every field (bigint core and EMT class)", () => {
  let n = 0;
  for (const row of vectors.instants) {
    const ns = BigInt(row.unix_ns);
    const f = emt.fromUnixNs(ns);
    const t = new EMT(ns);
    for (const [key, prop] of CAL) {
      assert.strictEqual(f[prop], row[key], `${row.unix_ns} ${key}`);
      assert.strictEqual(t[prop], row[key], `${row.unix_ns} ${key}`);
    }
    assert.strictEqual(f.nsOfDay, BigInt(row.ns_of_day));
    assert.strictEqual(t.nsOfDay, BigInt(row.ns_of_day));
    assert.strictEqual(emt.toUnixNs(f.weekYear, f.day, f.nsOfDay), ns);
    assert.ok(EMT.of(t.weekYear, t.day, t.nsOfDay).equals(t));
    n++;
  }
  assert.strictEqual(n, 6576);
});

test("instants: all 6576 rows, every written form", () => {
  let n = 0;
  for (const row of vectors.instants) {
    const ns = BigInt(row.unix_ns);
    const t = new EMT(ns);
    const got = {
      date: t.date(), stamp3: t.stamp(3), stamp5: t.stamp(), stamp9: t.stamp(9),
      restricted3: t.restricted(3), url3: t.url(3), short3: t.short(), time3: t.time(),
      time5: t.time(5), clock3: t.clock(), clock5: t.clock(5), mjd0: t.mjd(0), mjd3: t.mjd(3),
      mjd5: t.mjd(),
    };
    for (const [key, value] of Object.entries(got)) assert.strictEqual(value, row[key], `${row.unix_ns} ${key}`);
    assert.strictEqual(emt.formatStamp(ns, 0), row.date);
    assert.strictEqual(emt.formatDate(ns), row.date);
    assert.strictEqual(emt.formatStamp(ns), row.stamp5);
    assert.strictEqual(String(t), row.stamp5);
    assert.strictEqual(`${t}`, row.stamp5);
    assert.strictEqual(emt.formatRestricted(ns, 3), row.restricted3);
    assert.strictEqual(emt.formatUrl(ns, 3), row.url3);
    assert.strictEqual(emt.formatShort(ns), row.short3);
    assert.strictEqual(emt.formatTime(ns), row.time3);
    assert.strictEqual(emt.formatClock(ns, 5), row.clock5);
    assert.strictEqual(emt.formatMjd(ns, 3), row.mjd3);
    n++;
  }
  assert.strictEqual(n, 6576);
});

test("instants: parse(format(t, p)) <= t < parse(format(t, p)) + 10^-p day", () => {
  for (const row of vectors.instants) {
    const ns = BigInt(row.unix_ns);
    for (const [key, digits, parser] of [
      ["date", 0, emt.parse], ["stamp3", 3, emt.parse], ["stamp5", 5, emt.parse],
      ["stamp9", 9, emt.parse], ["restricted3", 3, emt.parse], ["url3", 3, emt.parseUrl],
      ["mjd0", 0, emt.parse], ["mjd3", 3, emt.parse], ["mjd5", 5, emt.parse],
    ]) {
      const start = parser(row[key]);
      assert.ok(start <= ns && (ns - start) * 10n ** BigInt(digits) < NS_PER_DAY, `${row.unix_ns} ${key}`);
      assert.strictEqual(new EMT(ns).truncate(digits).unixNs, start, `${row.unix_ns} ${key}`);
    }
    assert.ok(emt.parseTime(row.time5) <= BigInt(row.ns_of_day));
    assert.ok(emt.isStamp(row.stamp5) && !emt.isStamp(row.restricted3));
  }
});

test("instants: the fast millisecond path agrees with the vectors at millisecond resolution", () => {
  // Every row is inside Date's range. Calendar fields and date-level forms are compared with
  // the vectors directly; fractional forms are compared directly for the 2767 rows that are
  // whole milliseconds, and with the bigint core on the floored instant for the rest.
  let rows = 0, wholeMs = 0;
  for (const row of vectors.instants) {
    const ns = BigInt(row.unix_ns);
    const floored = emt.floorDiv(ns, 1_000_000n);
    const t = Number(floored);
    assert.ok(Math.abs(t) <= 8.64e15);
    const f = ms.fields(t);
    for (const [key, prop] of CAL) assert.strictEqual(f[prop], row[key], `${row.unix_ns} ${key}`);
    assert.strictEqual(BigInt(f.msOfDay), BigInt(row.ns_of_day) / 1_000_000n);
    assert.strictEqual(ms.date(t), row.date);
    assert.strictEqual(ms.mjd(t, 0), row.mjd0);
    assert.strictEqual(ms.stamp(t, 0), row.date);
    const exact = ns % 1_000_000n === 0n;
    const ref = floored * 1_000_000n;
    const expect = (key, fn, p) => (exact ? row[key] : fn(ref, p));
    assert.strictEqual(ms.stamp(t, 3), expect("stamp3", emt.formatStamp, 3));
    assert.strictEqual(ms.stamp(t), expect("stamp5", emt.formatStamp, 5));
    assert.strictEqual(ms.stamp(t, 9), expect("stamp9", emt.formatStamp, 9));
    assert.strictEqual(ms.restricted(t, 3), expect("restricted3", emt.formatRestricted, 3));
    assert.strictEqual(ms.url(t, 3), expect("url3", emt.formatUrl, 3));
    assert.strictEqual(ms.short(t), expect("short3", emt.formatShort, 3));
    assert.strictEqual(ms.time(t), expect("time3", emt.formatTime, 3));
    assert.strictEqual(ms.time(t, 5), expect("time5", emt.formatTime, 5));
    assert.strictEqual(ms.clock(t), expect("clock3", emt.formatClock, 3));
    assert.strictEqual(ms.clock(t, 5), expect("clock5", emt.formatClock, 5));
    assert.strictEqual(ms.mjd(t, 3), expect("mjd3", emt.formatMjd, 3));
    assert.strictEqual(ms.mjd(t), expect("mjd5", emt.formatMjd, 5));
    // and through Date
    assert.strictEqual(ms.stamp(new Date(t)), ms.stamp(t));
    assert.strictEqual(EMT.fromDate(new Date(t)).unixNs, ref);
    assert.strictEqual(new EMT(ns).toDate().getTime(), t);
    rows++;
    if (exact) wholeMs++;
  }
  assert.strictEqual(rows, 6576);
  assert.strictEqual(wholeMs, 2767);
});

test("parse_ok: 29 cases", () => {
  assert.strictEqual(vectors.parse_ok.length, 29);
  for (const c of vectors.parse_ok) {
    assert.strictEqual(emt.parse(c.input), BigInt(c.unix_ns), c.input);
    assert.strictEqual(EMT.parse(c.input).unixNs, BigInt(c.unix_ns), c.input);
    assert.ok([0, 1].includes(ms.parse(c.input) - Number(emt.floorDiv(BigInt(c.unix_ns), 1_000_000n))), c.input);
  }
});

test("parse_bad: 41 strings are rejected", () => {
  assert.strictEqual(vectors.parse_bad.length, 41);
  for (const s of vectors.parse_bad) {
    assert.throws(() => emt.parse(s), emt.EMTParseError, JSON.stringify(s));
    assert.throws(() => EMT.parse(s), RangeError, JSON.stringify(s));
    assert.throws(() => ms.parse(s), RangeError, JSON.stringify(s));
    assert.strictEqual(emt.isStamp(s), false);
  }
});

test("parse_url_ok: 3 cases", () => {
  assert.strictEqual(vectors.parse_url_ok.length, 3);
  for (const c of vectors.parse_url_ok) {
    assert.strictEqual(emt.parseUrl(c.input), BigInt(c.unix_ns));
    assert.strictEqual(EMT.parseUrl(c.input).unixNs, BigInt(c.unix_ns));
  }
});

test("time_ok: 9 cases; time_bad: 17 strings are rejected", () => {
  assert.strictEqual(vectors.time_ok.length, 9);
  for (const c of vectors.time_ok) assert.strictEqual(emt.parseTime(c.input), BigInt(c.ns_of_day), c.input);
  assert.strictEqual(vectors.time_bad.length, 17);
  for (const s of vectors.time_bad) assert.throws(() => emt.parseTime(s), emt.EMTParseError, JSON.stringify(s));
});

test("years: 863 week-years, start and length", () => {
  assert.strictEqual(vectors.years.length, 863);
  for (const row of vectors.years) {
    const y = row.week_year;
    assert.strictEqual(emt.yearStart(y), row.start_unix_day);
    assert.strictEqual(emt.yearLength(y), row.length);
    assert.strictEqual(emt.isLongYear(y), row.length === 371);
    const first = EMT.of(y, 0);
    assert.strictEqual(first.unixDay, row.start_unix_day);
    assert.strictEqual(first.weekday, 0);
    assert.strictEqual(first.yearLength, row.length);
    assert.ok(EMT.of(y, row.length - 1).plusDays(1).equals(EMT.of(y + 1, 0)));
    assert.throws(() => EMT.of(y, row.length), RangeError);
  }
});

test("plus_years: 9 cases, clamp and raise", () => {
  assert.strictEqual(vectors.plus_years.length, 9);
  for (const c of vectors.plus_years) {
    const r = emt.plusYears(c.week_year, c.day, c.years);
    assert.deepStrictEqual([r.weekYear, r.day, r.clamped], [c.result_week_year, c.result_day, c.clamped]);
    const t = EMT.of(c.week_year, c.day, 12345n);
    const moved = t.plusYears(c.years);
    assert.deepStrictEqual([moved.weekYear, moved.day, moved.nsOfDay], [c.result_week_year, c.result_day, 12345n]);
    if (c.clamped) {
      assert.throws(() => emt.plusYears(c.week_year, c.day, c.years, "raise"), RangeError);
      assert.throws(() => t.plusYears(c.years, { overflow: "raise" }), RangeError);
    } else {
      assert.ok(t.plusYears(c.years, { overflow: "raise" }).equals(moved));
    }
  }
});

test("durations: 9 cases", () => {
  assert.strictEqual(vectors.durations.length, 9);
  for (const c of vectors.durations) {
    const ns = BigInt(c.ns);
    const d = new Duration(ns);
    assert.strictEqual(emt.formatDuration(ns, "d", 3), c.d3);
    assert.strictEqual(String(d), c.d3);
    assert.strictEqual(d.format(), c.d3);
    assert.strictEqual(d.format("d", 6), c.d6);
    assert.strictEqual(d.format("md", 1), c.md1);
    assert.strictEqual(d.format("md", 0), c.md0);
    assert.strictEqual(d.format("ud", 0), c.ud0);
    assert.strictEqual(d.format("µd", 0), c.ud0);
  }
});

test("spec version matches the vectors", () => {
  assert.strictEqual(vectors.spec_version, emt.SPEC_VERSION);
});

test("roundtrip: 407 rows; parsing returns the earliest nanosecond in the named interval", () => {
  assert.strictEqual(vectors.roundtrip.length, 407);
  for (const row of vectors.roundtrip) {
    const ns = BigInt(row.unix_ns);
    const t = new EMT(ns);
    for (const p of [12, 14, 18]) {
      const stamp = row[`stamp${p}`], mjd = row[`mjd${p}`], want = BigInt(row[`parsed${p}`]);
      assert.strictEqual(t.stamp(p), stamp);
      assert.strictEqual(t.mjd(p), mjd);
      assert.strictEqual(emt.parse(stamp), want, stamp);
      assert.strictEqual(emt.parse(mjd), want, mjd);
      assert.strictEqual(t.truncate(p).unixNs, want);
      assert.strictEqual(emt.formatStamp(want, p), stamp);
      assert.strictEqual(emt.formatMjd(want, p), mjd);
      assert.strictEqual(emt.parse(t.restricted(p)), want);
      assert.strictEqual(emt.parseUrl(t.url(p)), want);
    }
    assert.strictEqual(BigInt(row.parsed14), ns);
    assert.strictEqual(BigInt(row.parsed18), ns);
    assert.strictEqual(t.time(18), row.time18);
    assert.strictEqual(emt.parseTime(row.time18), t.nsOfDay);
    assert.ok(EMT.parse(t.lossless()).equals(t) && t.lossless().length <= row.stamp14.length);
    assert.ok(EMT.parse(JSON.parse(JSON.stringify(t))).equals(t));
    // the same rule at Date's resolution: text finer than a millisecond carries a Date exactly
    const whole = Number(emt.floorDiv(ns, 1_000_000n));
    for (const p of [8, 12, 14, 18]) {
      assert.strictEqual(ms.parse(ms.stamp(whole, p)), whole, `${whole} ${p}`);
      assert.strictEqual(ms.parse(ms.mjd(whole, p)), whole, `${whole} ${p}`);
    }
  }
});

test("duration_ok: 27 cases (dd and cd included); duration_bad: 26 strings are rejected", () => {
  assert.strictEqual(vectors.duration_ok.length, 27);
  for (const c of vectors.duration_ok) {
    assert.strictEqual(emt.parseDuration(c.input), BigInt(c.ns), c.input);
    assert.strictEqual(Duration.parse(c.input).ns, BigInt(c.ns), c.input);
  }
  assert.strictEqual(vectors.duration_bad.length, 26);
  for (const s of vectors.duration_bad) {
    assert.throws(() => emt.parseDuration(s), emt.EMTParseError, JSON.stringify(s));
    assert.throws(() => Duration.parse(s), RangeError, JSON.stringify(s));
  }
});

test("duration_roundtrip: 200 rows; durations parse by the earliest-value rule on the magnitude", () => {
  assert.strictEqual(vectors.duration_roundtrip.length, 200);
  for (const row of vectors.duration_roundtrip) {
    const d = new Duration(BigInt(row.ns));
    for (const [key, unit, p] of [["d18", "d", 18], ["d14", "d", 14], ["md15", "md", 15], ["ud12", "ud", 12], ["d6", "d", 6]]) {
      assert.strictEqual(d.format(unit, p), row[key], `${row.ns} ${key}`);
      const back = Duration.parse(row[key]);
      assert.strictEqual(back.ns, BigInt(row["parsed_" + key]), `${row.ns} ${key}`);
      assert.strictEqual(back.format(unit, p), row[key]);
    }
    assert.ok(Duration.parse(row.d14).equals(d));
  }
});

test("spoken: all 1000 three-digit times", () => {
  assert.strictEqual(vectors.spoken.length, 1000);
  for (const row of vectors.spoken) {
    assert.strictEqual(emt.spoken(row.millidays), row.text);
    assert.strictEqual(new EMT(BigInt(row.millidays) * 86_400_000_000n + 5n).spoken(), row.text);
    assert.strictEqual(ms.spoken(row.millidays * 86_400 + 86_399), row.text);
    assert.strictEqual(ms.spoken(row.millidays * 86_400 - 5 * 86_400_000), row.text); // before 1970
  }
  assert.throws(() => emt.spoken(1000), RangeError);
  assert.throws(() => emt.spoken(-1), RangeError);
  assert.throws(() => emt.spoken(5.5), TypeError);
});
