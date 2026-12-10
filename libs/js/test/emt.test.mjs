// The EMT and Duration value types, the Date adapter, and seeded property tests.
import assert from "node:assert/strict";
import { test } from "node:test";
import * as emt from "../dist/esm/index.js";
import { NS_PER_DAY, randomBig, rng } from "./helpers.mjs";

const { EMT, Duration, ms } = emt;
const T = EMT.parse("2026@346.53412");

test("no bare `year` anywhere (SPEC section 2)", () => {
  const names = (o) => {
    const out = new Set();
    for (let p = o; p && p !== Object.prototype && p !== Function.prototype; p = Object.getPrototypeOf(p)) {
      for (const k of Object.getOwnPropertyNames(p)) out.add(k);
    }
    return out;
  };
  for (const o of [EMT, T, T.fields, ms.fields(0), Duration, emt, ms]) {
    assert.ok(!names(o).has("year"), "found a property called year");
    assert.ok(![...names(o)].some((k) => /^(get|set)?year$/i.test(k)));
  }
  assert.strictEqual(T.year, undefined);
  assert.strictEqual(T.weekYear, 2026);
});

test("fields and derived values", () => {
  assert.deepStrictEqual({ ...T.fields }, {
    weekYear: 2026, day: 346, weekday: 3, week: 49, quarter: 3, leapWeek: false, longYear: true,
    mjdDay: 61384, nsOfDay: 46147968000000n,
  });
  assert.deepStrictEqual([T.isoWeek, T.isoWeekday, T.weekdayName, T.millidays, T.unixDay, T.yearLength],
    [50, 4, "Thursday", 534, 20797, 371]);
  const leap = EMT.parse("2026@368");
  assert.deepStrictEqual([leap.quarter, leap.leapWeek, leap.week, leap.isoWeek], [4, true, 52, 53]);
  assert.strictEqual(leap.toIso(0), "2027-01-01T00:00:00Z"); // the SPEC's own example
  assert.strictEqual(new EMT(-1n).nsOfDay, NS_PER_DAY - 1n);
  assert.strictEqual(new EMT(-1n).unixDay, -1);
  assert.ok(Object.isFrozen(T.fields));
});

test("immutable, comparable, serialisable", () => {
  "use strict";
  assert.throws(() => { T.unixNs = 0n; }, TypeError);
  assert.throws(() => { T.weekYear = 1; }, TypeError);
  assert.throws(() => { new Duration(1n).ns = 2n; }, TypeError);
  const a = new EMT(1n), b = new EMT(2n);
  assert.ok(a < b && b > a && a <= a && !(a > b));
  assert.ok(a.equals(new EMT(1n)) && !a.equals(b) && !a.equals(1n) && !a.equals(null));
  assert.deepStrictEqual([b, a].sort(EMT.compare), [a, b]);
  assert.strictEqual(EMT.compare(a, a), 0);
  assert.strictEqual(JSON.stringify({ at: T, took: Duration.DAY }), '{"at":"2026@346.53412","took":"86400000000000"}');
  assert.strictEqual(JSON.stringify(new EMT(1n)), '"1970@003.00000000000001"'); // lossless, never longer than 14 digits
  assert.strictEqual(Object.prototype.toString.call(T), "[object EMT]");
  assert.ok(Duration.DAY < Duration.WEEK && Duration.DAY.equals(Duration.of({ days: 1 })));
});

test("floats and wrong types are refused (SPEC section 4.5)", () => {
  for (const bad of [1, 1.5, "1", null, undefined]) assert.throws(() => new EMT(bad), TypeError);
  assert.throws(() => EMT.fromUnixMs(1.5), TypeError);
  assert.throws(() => EMT.fromUnixMs(NaN), TypeError);
  assert.throws(() => EMT.fromUnixSeconds(Date.now() / 1000 + 0.5), TypeError);
  assert.throws(() => EMT.of(2026, 346.5), TypeError);
  assert.throws(() => EMT.of(2026, 346, 0), TypeError);
  assert.throws(() => new Duration(0.5), TypeError);
  assert.throws(() => Duration.of({ days: 0.5 }), TypeError);
  assert.throws(() => Duration.DAY.times(0.5), TypeError);
  assert.throws(() => T.stamp(3.5), TypeError);
  assert.throws(() => T.stamp("3"), TypeError);
  assert.throws(() => ms.stamp(1.5), RangeError);
  assert.throws(() => ms.stamp(NaN), RangeError);
  assert.throws(() => ms.stamp(new Date(NaN)), RangeError);
  assert.throws(() => EMT.fromDate(new Date(NaN)), RangeError);
  assert.throws(() => EMT.fromDate("2026-12-10"), RangeError);
  assert.throws(() => emt.parse(2026), TypeError);
  assert.throws(() => T.plus(1), TypeError);
  assert.throws(() => new EMT(10n ** 40n), RangeError);
});

test("constructors agree", () => {
  const ns = T.unixNs;
  assert.ok(EMT.fromUnixNs(ns).equals(T));
  assert.strictEqual(EMT.fromUnixMs(1796906937600).unixNs, 1796906937600000000n);
  assert.strictEqual(EMT.fromUnixMs(1796906937600n).unixNs, 1796906937600000000n);
  assert.strictEqual(EMT.fromUnixSeconds(1796906937).unixNs, 1796906937000000000n);
  assert.ok(EMT.of(2026, 346, T.nsOfDay).equals(T));
  assert.ok(EMT.fromMjd(61384, T.nsOfDay).equals(T));
  assert.strictEqual(EMT.fromMjd(40587).unixNs, 0n);
  assert.ok(EMT.fromIso("2026-12-10T12:49:07.968Z").equals(T));
  assert.strictEqual(T.toUnixMs(), 1796906947968);
  assert.strictEqual(T.toUnixSeconds(), 1796906947n);
  assert.strictEqual(new EMT(-1n).toUnixMs(), -1);
  assert.strictEqual(new EMT(-1n).toUnixSeconds(), -1n);
  const before = Date.now(), now = EMT.now().toUnixMs(), after = Date.now();
  assert.ok(before <= now && now <= after);
  assert.match(ms.now(3), /^[0-9]{4}@[0-9]{3}\.[0-9]{3}$/);
});

test("Date adapter", () => {
  const d = new Date("2026-12-10T12:49:07.968Z");
  assert.ok(EMT.fromDate(d).equals(T));
  assert.strictEqual(T.toDate().getTime(), d.getTime());
  assert.strictEqual(new EMT(T.unixNs + 999_999n).toDate().getTime(), d.getTime()); // floored
  assert.strictEqual(new EMT(-1n).toDate().getTime(), -1);
  assert.strictEqual(EMT.fromDate(new Date(Date.UTC(2027, 0, 1))).stamp(3), "2026@368.000");
  assert.strictEqual(new Date(Date.UTC(2027, 0, 1)).getUTCFullYear(), 2027); // the hazard the naming rule exists for
  assert.strictEqual(EMT.fromDate(new Date(8.64e15)).toDate().getTime(), 8.64e15);
  assert.strictEqual(EMT.fromDate(new Date(-8.64e15)).toDate().getTime(), -8.64e15);
  assert.throws(() => new EMT(8_640_000_000_000_001n * 1_000_000n).toDate(), RangeError);
  assert.strictEqual(ms.stamp(d, 3), "2026@346.534");
  assert.strictEqual(ms.stamp(8.64e15, 3), EMT.fromUnixMs(8.64e15).stamp(3));
  assert.throws(() => ms.stamp(8.64e15 + 1), RangeError);
});

test("range limits: ten-digit week-years, refused cleanly beyond", () => {
  const far = EMT.parse("9999999999@000");
  assert.strictEqual(far.weekYear, 9999999999);
  assert.strictEqual(far.stamp(0), "9999999999@000");
  assert.strictEqual(EMT.parse("-9999999999@000").plusDays(1).day, 1);
  assert.strictEqual(EMT.fromIso(far.toIso()).unixNs, far.unixNs);
  assert.throws(() => EMT.parse("10000000000@000"), emt.EMTParseError);
  assert.throws(() => EMT.parse("mjd99999999999999"), emt.EMTParseError);
  assert.throws(() => EMT.of(10000000000, 0), RangeError);
  assert.throws(() => far.plusYears(1), RangeError);
  assert.throws(() => new EMT(10n ** 30n), RangeError);
  assert.strictEqual(EMT.parse("mjd3650000000000").mjdDay, 3650000000000);
});

test("precision limits", () => {
  assert.strictEqual(T.stamp(18), "2026@346.534120000000000000");
  assert.strictEqual(ms.stamp(T.toUnixMs(), 18), "2026@346.534120000000000000");
  for (const call of [() => T.stamp(19), () => T.stamp(-1), () => T.time(2), () => T.time(19),
    () => T.clock(0), () => T.mjd(19), () => T.short(-1), () => T.toIso(10),
    () => Duration.DAY.format("d", 19), () => Duration.DAY.format("h"), () => Duration.DAY.format("toString"),
    () => ms.time(0, 2), () => ms.clock(0, 0), () => ms.stamp(0, 19)]) {
    assert.throws(call, RangeError);
  }
});

test("arithmetic", () => {
  const { DAY, WEEK, MILLIDAY } = Duration;
  assert.ok(T.plus(DAY).equals(T.plusDays(1)) && T.plus(WEEK).equals(T.plusWeeks(1)));
  assert.strictEqual(T.plus(WEEK).weekday, T.weekday);
  assert.strictEqual(T.plus(DAY).day, 347);
  assert.strictEqual(T.plus(MILLIDAY).millidays, 535);
  assert.ok(T.minus(DAY).equals(T.plusDays(-1)));
  assert.ok(T.plus(DAY).since(T).equals(DAY) && T.until(T.plus(DAY)).equals(DAY));
  assert.ok(T.startOfDay().equals(EMT.parse("2026@346")));
  assert.ok(T.startOfWeek().equals(EMT.parse("2026@343")));
  assert.ok(T.startOfWeekYear().equals(EMT.parse("2026@000")));
  assert.ok(T.truncate(3).equals(EMT.parse("2026@346.534")) && T.truncate(0).equals(T.startOfDay()));
  assert.ok(EMT.parse("2026@370.5").plusYears(1).equals(EMT.parse("2027@363.5")));
  assert.throws(() => EMT.parse("2026@370.5").plusYears(1, { overflow: "raise" }), RangeError);
  assert.throws(() => T.plusYears(1, { overflow: "wrap" }), RangeError);
  assert.throws(() => T.plusDays(0.5), TypeError);
  const d = Duration.of({ days: 1, millidays: 2, microdays: 3, ms: 4, ns: 5 });
  assert.strictEqual(d.ns, 86_400_000_000_000n + 2n * 86_400_000_000n + 3n * 86_400_000n + 4_000_000n + 5n);
  assert.ok(DAY.times(7).equals(WEEK) && DAY.negated().abs().equals(DAY) && DAY.minus(DAY).equals(new Duration()));
  assert.strictEqual(Duration.of({ millidays: 62, microdays: 500 }).toString(), "0.062d");
  assert.strictEqual(Duration.of({ millidays: 62, microdays: 500 }).toMilliseconds(), 5_400_000);
  assert.strictEqual(new Duration(-1_999_999n).toMilliseconds(), -1); // toward zero
  assert.strictEqual(new Duration(-5_400_000_000_000n).format("md", 1), "-62.5md");
});

test("ISO 8601 text", () => {
  const f = (s) => EMT.fromIso(s).unixNs;
  assert.strictEqual(f("1970-01-01"), 0n);
  assert.strictEqual(f("1970-01-01T00:00Z"), 0n);
  assert.strictEqual(f("1970-01-01 00:00:00"), 0n);
  assert.strictEqual(f("1970-01-01T09:00:00+09:00"), 0n);
  assert.strictEqual(f("1969-12-31T19:00:00-0500"), 0n);
  assert.strictEqual(f("1970-01-01T01:00+01"), 0n);
  assert.strictEqual(f("1970-01-01T00:00:00.000000001Z"), 1n);
  assert.strictEqual(f("1970-01-01T00:00:00,5Z"), 500_000_000n);
  assert.strictEqual(f("0000-01-03"), emt.parse("0000@000"));
  assert.strictEqual(EMT.fromIso("-0001-01-01").toIso(0), "-0001-01-01T00:00:00Z");
  assert.strictEqual(EMT.fromIso("+10000-01-01").toIso(0), "+10000-01-01T00:00:00Z");
  assert.strictEqual(new EMT(-1n).toIso(), "1969-12-31T23:59:59.999999999Z");
  assert.strictEqual(new EMT(-1n).toIso(0), "1969-12-31T23:59:59Z");
  for (const bad of ["", "2026-12-10T12:48:60Z", "2026-02-30", "2026-13-01", "2026-12-10T24:00:00Z",
    "2026-12-10T12", "20261210", "2026-12-10 ", "-0000-01-01", "2026-12-10T12:00:00+25:00",
    "2026-12-10T12:00:00.1234567890Z", "2023-02-29", "２０２６-12-10", "2026-12-10\n"]) {
    assert.throws(() => EMT.fromIso(bad), RangeError, JSON.stringify(bad));
  }
});

test("property: toIso agrees with Date.toISOString, fields agree with an independent ISO-week computation", () => {
  const rand = rng(1);
  const DAY_MS = 86_400_000;
  for (let i = 0; i < 20000; i++) {
    const t = Math.floor((rand() * 2 - 1) * 2e14); // about years -4300 to 8300
    const d = new Date(t);
    const e = EMT.fromUnixMs(t);
    assert.strictEqual(e.toIso(3), d.toISOString().replace(/^\+0/, "+").replace(/^([+-])0+(?=[0-9]{4}-)/, "$1").replace(/^\+(?=[0-9]{4}-)/, ""));
    // the textbook algorithm, written with Date's UTC methods
    const dayNum = (d.getUTCDay() + 6) % 7;
    const thursday = new Date(Math.floor(t / DAY_MS) * DAY_MS + (3 - dayNum) * DAY_MS);
    const weekYear = thursday.getUTCFullYear();
    const jan1 = Date.UTC(weekYear, 0, 1) - (weekYear >= 0 && weekYear < 100 ? Date.UTC(weekYear, 0, 1) - new Date(0).setUTCFullYear(weekYear, 0, 1) : 0);
    const week = Math.floor((thursday.getTime() - jan1) / (7 * DAY_MS));
    assert.deepStrictEqual([e.weekYear, e.week, e.weekday, e.day], [weekYear, week, dayNum, week * 7 + dayNum], String(t));
    const f = ms.fields(t);
    assert.deepStrictEqual([f.weekYear, f.week, f.weekday, f.day], [weekYear, week, dayNum, week * 7 + dayNum]);
  }
});

test("property: the millisecond path equals the bigint core for every form and precision", () => {
  const rand = rng(2);
  const edge = [0, -1, 1, 86_399_999, 86_400_000, -86_400_000, -86_400_001, 8.64e15, -8.64e15];
  for (let i = 0; i < 6000; i++) {
    const t = i < edge.length ? edge[i] : Math.floor((rand() * 2 - 1) * (i % 3 ? 4e12 : 8.64e15));
    const ns = BigInt(t) * 1_000_000n;
    const p = i % 19;
    assert.strictEqual(ms.stamp(t, p), emt.formatStamp(ns, p));
    assert.strictEqual(ms.restricted(t, p), emt.formatRestricted(ns, p));
    assert.strictEqual(ms.url(t, p), emt.formatUrl(ns, p));
    assert.strictEqual(ms.short(t, p), emt.formatShort(ns, p));
    assert.strictEqual(ms.mjd(t, p), emt.formatMjd(ns, p), `${t} ${p}`);
    if (p >= 3) assert.strictEqual(ms.time(t, p), emt.formatTime(ns, p));
    if (p >= 1) assert.strictEqual(ms.clock(t, p), emt.formatClock(ns, p));
    const a = ms.fields(t), b = emt.fromUnixNs(ns);
    const { msOfDay: _m, ...calA } = a, { nsOfDay: _n, ...calB } = b;
    assert.deepStrictEqual(calA, calB);
    assert.strictEqual(BigInt(a.msOfDay) * 1_000_000n, b.nsOfDay);
  }
});

test("property: round-trip laws at every precision, arbitrary bigint instants", () => {
  const rand = rng(3);
  for (let i = 0; i < 3000; i++) {
    const ns = randomBig(rand, [10n ** 12n, 10n ** 15n, 10n ** 18n, 2n * 10n ** 20n, 10n ** 22n][i % 5]);
    const t = new EMT(ns);
    assert.ok(EMT.of(t.weekYear, t.day, t.nsOfDay).equals(t));
    assert.ok(EMT.fromIso(t.toIso()).equals(t));
    assert.ok(EMT.parse(t.lossless()).equals(t));
    for (let p = 0; p <= 18; p++) {
      for (const [name, parser] of [["stamp", emt.parse], ["restricted", emt.parse], ["url", emt.parseUrl], ["mjd", emt.parse]]) {
        const text = t[name](p);
        const back = parser(text);
        // parse(format(t, p)) <= t, within 10^-p day; format(parse(s), p) = s; exact from 14 digits
        assert.ok(back <= ns && (ns - back) * 10n ** BigInt(p) < NS_PER_DAY, `${ns} ${p} ${text}`);
        assert.strictEqual(new EMT(back)[name](p), text);
        if (p >= 14) assert.strictEqual(back, ns, `${ns} ${p} ${text}`);
      }
      if (p >= 3) {
        const tod = emt.parseTime(t.time(p));
        assert.ok(tod <= t.nsOfDay && (p < 14 || tod === t.nsOfDay));
      }
    }
  }
  assert.strictEqual(new EMT(-1n).stamp(18), "1970@002.999999999999988425");
  assert.strictEqual(emt.parse(new EMT(-1n).stamp(18)), -1n);
});

test("property: text carries a Date exactly from 8 digits (the rule at millisecond resolution)", () => {
  const rand = rng(5);
  for (let i = 0; i < 5000; i++) {
    const t = Math.floor((rand() * 2 - 1) * (i % 2 ? 4e12 : 8.6e15));
    for (const p of [8, 9, 11, 12, 14, 18]) {
      assert.strictEqual(ms.parse(ms.stamp(t, p)), t, `${t} ${p}`);
      assert.strictEqual(ms.parse(ms.mjd(t, p)), t, `${t} ${p}`);
      assert.strictEqual(ms.parse(ms.restricted(t, p)), t);
    }
    for (const p of [0, 3, 5, 7]) {
      const back = ms.parse(ms.stamp(t, p));
      assert.ok(back <= t && ms.stamp(back, p) === ms.stamp(t, p));
    }
    assert.strictEqual(EMT.parse(EMT.fromUnixMs(t).lossless()).toDate().getTime(), t);
  }
  const d = new Date("2026-12-10T12:48:57.601Z");
  assert.strictEqual(ms.parse(ms.stamp(d, 8)), d.getTime());
});

test("durations parse strictly, and text round-trips", () => {
  assert.ok(Duration.parse("62.5md").equals(Duration.of({ millidays: 62, microdays: 500 })));
  assert.ok(Duration.parse("0.0625d").equals(Duration.parse("62.5md")));
  assert.strictEqual(Duration.parse("10µd").ns, 864_000_000n);
  assert.strictEqual(Duration.parse("-1.5d").ns, -129_600_000_000_000n);
  assert.strictEqual(Duration.parse("-0d").ns, 0n);
  assert.strictEqual(Duration.parse(Duration.DAY.format("ud", 0)).ns, Duration.DAY.ns);
  const rand = rng(6);
  for (let i = 0; i < 3000; i++) {
    const d = new Duration(randomBig(rand, [10n ** 6n, 10n ** 14n, 10n ** 20n][i % 3]));
    for (const unit of ["d", "md", "ud"]) {
      for (const p of [0, 3, 11, 14, 18]) {
        const text = d.format(unit, p), back = Duration.parse(text);
        assert.strictEqual(back.format(unit, p), text); // format(parse(s)) = s
        if (p >= 14) assert.ok(back.equals(d), `${d.ns} ${text}`); // exact from 14 digits
      }
    }
  }
  assert.strictEqual(Duration.parse(new Duration(86_399_999_999_999n).format("d", 18)).ns, 86_399_999_999_999n);
  assert.throws(() => emt.parseDuration(5), emt.EMTParseError);
});

test("property: untilNextTick lands exactly on the next change of the text", () => {
  const rand = rng(4);
  for (let i = 0; i < 4000; i++) {
    const t = Math.floor(rand() * 4e12);
    const p = i % 8;
    const wait = ms.untilNextTick(t, p);
    assert.ok(wait >= 1 && wait <= 86_400_000);
    assert.notStrictEqual(ms.stamp(t + wait, p), ms.stamp(t, p), `${t} ${p}`);
    assert.strictEqual(ms.stamp(t + wait - 1, p), ms.stamp(t, p), `${t} ${p}`);
  }
});

test("calendar invariant: 71 long years in every 400", () => {
  let long = 0;
  for (let y = 2000; y < 2400; y++) {
    const n = emt.yearLength(y);
    assert.ok(n === 364 || n === 371);
    if (n === 371) long++;
    assert.strictEqual(EMT.of(y, 0).weekday, 0);
    assert.strictEqual(EMT.of(y, n - 1, NS_PER_DAY - 1n).plus(new Duration(1n)).weekYear, y + 1);
  }
  assert.strictEqual(long, 71);
});
