// Adapters: Temporal (via a polyfill, dev dependency only), luxon, date-fns, dayjs, moment.
// Each is cross-checked against the library's own ISO-week arithmetic on the vectors.
process.env.TZ = "America/St_Johns"; // a deliberately awkward local zone: results must not depend on it

import assert from "node:assert/strict";
import { test } from "node:test";
import { Temporal as PolyfillTemporal } from "@js-temporal/polyfill";
import { DateTime, Duration as LuxonDuration } from "luxon";
import * as dateFns from "date-fns";
import dayjs from "dayjs";
import dayjsUtc from "dayjs/plugin/utc.js";
import moment from "moment";
import { EMT, Duration, floorDiv } from "../dist/esm/index.js";
import * as temporal from "../dist/esm/temporal.js";
import * as luxon from "../dist/esm/luxon.js";
import * as fns from "../dist/esm/date-fns.js";
import emtDayjs, { emtPlugin } from "../dist/esm/dayjs.js";
import installMoment, { installEMT } from "../dist/esm/moment.js";
import { vectors } from "./helpers.mjs";

const T = EMT.parse("2026@346.534"); // 2026-12-10T12:48:57.6Z
const ISO = "2026-12-10T12:48:57.600Z";

/** Rows whose instant a given library can hold, with the instant floored to the millisecond. */
function msRows(lo, hi) {
  const out = [];
  for (const row of vectors.instants) {
    const t = Number(floorDiv(BigInt(row.unix_ns), 1_000_000n));
    if (t >= lo && t <= hi) out.push([t, row]);
  }
  return out;
}

test("Temporal: Instant and ZonedDateTime, exact nanoseconds (polyfill passed explicitly)", () => {
  const native = temporal.hasTemporal();
  assert.strictEqual(native, typeof globalThis.Temporal === "object");
  if (!native) assert.throws(() => temporal.toInstant(T), /Temporal is not available/);
  const instant = PolyfillTemporal.Instant.from("2026-12-10T12:48:57.6Z");
  assert.ok(temporal.fromTemporal(instant).equals(T));
  assert.ok(temporal.fromInstant(instant).equals(T));
  const tokyo = instant.toZonedDateTimeISO("Asia/Tokyo");
  assert.ok(temporal.fromZonedDateTime(tokyo).equals(T)); // the zone is irrelevant
  assert.strictEqual(temporal.toInstant(T, PolyfillTemporal).toString(), "2026-12-10T12:48:57.6Z");
  const z = temporal.toZonedDateTime(T, "UTC", PolyfillTemporal);
  assert.strictEqual(z.timeZoneId, "UTC");
  assert.strictEqual(z.weekOfYear, T.isoWeek);
  assert.strictEqual(z.yearOfWeek, T.weekYear);
  assert.strictEqual(temporal.toZonedDateTime(T, "Asia/Tokyo", PolyfillTemporal).hour, 21);
  assert.ok(Math.abs(Number(temporal.now(PolyfillTemporal).unixNs / 1_000_000n) - Date.now()) < 5000);
  assert.throws(() => temporal.fromTemporal(PolyfillTemporal.PlainDate.from("2026-12-10")), TypeError);
  assert.throws(() => temporal.fromTemporal(new Date()), TypeError);
  // every vector Temporal can hold (±10^8 days), exactly to the nanosecond
  const limit = 86_400_000_000_000n * 100_000_000n;
  let n = 0;
  for (const row of vectors.instants) {
    const ns = BigInt(row.unix_ns);
    if (ns < -limit || ns > limit) continue;
    const i = temporal.toInstant(new EMT(ns), PolyfillTemporal);
    assert.strictEqual(i.epochNanoseconds, ns);
    const back = temporal.fromTemporal(i);
    assert.strictEqual(back.stamp(9), row.stamp9);
    if (n % 16 === 0) { // the polyfill's calendar maths is slow; cross-check a sample
      const zdt = i.toZonedDateTimeISO("UTC");
      assert.deepStrictEqual([zdt.yearOfWeek, zdt.weekOfYear, zdt.dayOfWeek], [row.week_year, row.week + 1, row.weekday + 1]);
    }
    n++;
  }
  assert.strictEqual(n, 6576);
});

test("luxon", () => {
  assert.ok(luxon.fromDateTime(DateTime.fromISO(ISO)).equals(T));
  assert.ok(luxon.fromDateTime(DateTime.fromISO(ISO, { zone: "Asia/Tokyo" })).equals(T));
  const dt = luxon.toDateTime(T);
  assert.strictEqual(dt.zoneName, "UTC");
  assert.strictEqual(dt.toISO(), ISO);
  assert.deepStrictEqual([dt.weekYear, dt.weekNumber, dt.weekday], [T.weekYear, T.isoWeek, T.isoWeekday]);
  assert.strictEqual(luxon.fromDateTime(DateTime.utc(2027, 1, 1)).stamp(3), "2026@368.000");
  assert.throws(() => luxon.fromDateTime(DateTime.invalid("nope")), RangeError);
  assert.throws(() => luxon.fromDateTime(new Date()), RangeError);
  assert.ok(luxon.fromLuxonDuration(LuxonDuration.fromObject({ minutes: 90 })).equals(Duration.of({ millidays: 62, microdays: 500 })));
  assert.throws(() => luxon.fromLuxonDuration(LuxonDuration.fromObject({ months: 1 })), RangeError);
  assert.strictEqual(luxon.toLuxonDuration(Duration.MILLIDAY).toMillis(), 86_400);
  const rows = msRows(-8.64e15, 8.64e15);
  for (const [t, row] of rows) {
    const d = luxon.toDateTime(EMT.fromUnixMs(t));
    assert.strictEqual(d.toMillis(), t);
    assert.strictEqual(luxon.fromDateTime(d).date(), row.date);
    assert.deepStrictEqual([d.weekYear, d.weekNumber - 1, d.weekday - 1], [row.week_year, row.week, row.weekday], row.unix_ns);
  }
  assert.strictEqual(rows.length, 6576);
});

test("date-fns", () => {
  const d = new Date(ISO);
  assert.strictEqual(fns.formatEMT(d, 3), "2026@346.534");
  assert.strictEqual(fns.formatEMT(d.getTime()), "2026@346.53400");
  assert.strictEqual(fns.formatEMTDate(d), "2026@346");
  assert.strictEqual(fns.formatEMTTime(d), "534emt");
  assert.strictEqual(fns.parseEMT("2026@346.534").toISOString(), ISO);
  assert.deepStrictEqual([fns.getEMTWeekYear(d), fns.getEMTDay(d)], [2026, 346]);
  assert.strictEqual(fns.getEMTFields(d).weekday, 3);
  assert.ok(fns.toEMT(d).equals(T));
  assert.strictEqual(fns.fromEMT(T).getTime(), d.getTime());
  assert.strictEqual(fns.getEMTWeekYear(new Date(Date.UTC(2027, 0, 1))), 2026);
  assert.throws(() => fns.formatEMT(new Date(NaN)), RangeError);
  assert.throws(() => fns.parseEMT("2025@364"), RangeError);
  // date-fns computes ISO weeks in the LOCAL zone; shift the instant so local fields equal UTC fields
  const rows = msRows(-6e13, 2.5e14); // date-fns ISO-week helpers are unreliable before year 100
  let n = 0;
  for (const [t, row] of rows) {
    const probe = new Date(t);
    const local = new Date(probe.getUTCFullYear(), probe.getUTCMonth(), probe.getUTCDate(), 12);
    if (probe.getUTCFullYear() < 100) continue;
    assert.strictEqual(fns.getEMTWeekYear(t), dateFns.getISOWeekYear(local), row.unix_ns);
    assert.strictEqual(fns.getEMTFields(t).week + 1, dateFns.getISOWeek(local), row.unix_ns);
    assert.strictEqual(fns.getEMTFields(t).weekday + 1, dateFns.getISODay(local), row.unix_ns);
    assert.strictEqual(fns.formatEMTDate(t), row.date);
    assert.ok([0, 1].includes(t - fns.parseEMT(fns.formatEMT(t, 9)).getTime())); // text names an interval: see README
    n++;
  }
  assert.ok(n > 5000, String(n));
});

test("dayjs plugin", () => {
  dayjs.extend(dayjsUtc);
  dayjs.extend(emtDayjs);
  assert.strictEqual(emtDayjs, emtPlugin);
  const d = dayjs(ISO);
  assert.strictEqual(d.emtStamp(3), "2026@346.534");
  assert.strictEqual(d.emtStamp(), "2026@346.53400");
  assert.strictEqual(d.emtDate(), "2026@346");
  assert.strictEqual(d.emtTime(), "534emt");
  assert.deepStrictEqual([d.emtWeekYear(), d.emtDay()], [2026, 346]);
  assert.ok(d.emt().equals(T));
  assert.strictEqual(dayjs.utc(ISO).emtStamp(3), d.local().emtStamp(3)); // UTC mode or local: same instant
  const back = dayjs.emt("2026@346.534");
  assert.strictEqual(back.toISOString(), ISO);
  assert.strictEqual(back.isUTC(), true);
  assert.strictEqual(dayjs.emt(T).valueOf(), d.valueOf());
  assert.strictEqual(dayjs.utc("2027-01-01").emtStamp(3), "2026@368.000");
  assert.strictEqual(dayjs.utc("2027-01-01").year(), 2027);
  assert.throws(() => dayjs("not a date").emtStamp(), RangeError);
  assert.throws(() => dayjs.emt("2025@364"), RangeError);
  const rows = msRows(-8.64e15, 8.64e15);
  for (const [t, row] of rows) {
    assert.strictEqual(dayjs(t).emtDate(), row.date);
    assert.strictEqual(dayjs(t).emtWeekYear(), row.week_year);
    assert.ok([0, 1].includes(t - dayjs.emt(dayjs.utc(t).emtStamp(9)).valueOf()));
  }
  assert.strictEqual(rows.length, 6576);
});

test("moment plugin", () => {
  assert.strictEqual(installMoment, installEMT);
  assert.strictEqual(installEMT(moment), moment);
  const m = moment(ISO);
  assert.strictEqual(m.emtStamp(3), "2026@346.534");
  assert.strictEqual(m.emtDate(), "2026@346");
  assert.strictEqual(m.emtTime(5), "534.00emt");
  assert.deepStrictEqual([m.emtWeekYear(), m.emtDay()], [2026, 346]);
  assert.ok(m.emt().equals(T));
  assert.strictEqual(moment.utc(ISO).emtStamp(3), moment(ISO).utcOffset(540).emtStamp(3));
  const back = moment.emt("2026@346.534");
  assert.strictEqual(back.toISOString(), ISO);
  assert.strictEqual(back.isUTC(), true);
  assert.strictEqual(moment.emt(T).valueOf(), m.valueOf());
  assert.strictEqual(moment.utc("2027-01-01").emtWeekYear(), 2026);
  assert.strictEqual(moment.utc("2027-01-01").year(), 2027);
  assert.throws(() => moment.invalid().emtStamp(), RangeError);
  const rows = msRows(-8.64e15, 8.64e15);
  for (const [t, row] of rows) {
    const u = moment.utc(t);
    assert.strictEqual(u.emtDate(), row.date);
    assert.deepStrictEqual([u.emtWeekYear(), u.emt().isoWeek, u.emt().isoWeekday],
      [u.isoWeekYear(), u.isoWeek(), u.isoWeekday()], row.unix_ns);
    assert.ok([0, 1].includes(t - moment.emt(u.emtStamp(9)).valueOf()));
  }
  assert.strictEqual(rows.length, 6576);
});
