// SPEC section 3a (draft 6): 1-based labels, dates in words, strict reading and recurrences.
// Every row of the five new sections of vectors/vectors.json, read from the file in full.
import assert from "node:assert/strict";
import { test } from "node:test";
import * as emt from "../dist/esm/index.js";
import { vectors } from "./helpers.mjs";

const { EMT, EMTParseError } = emt;
const STYLES = ["day", "quarter", "season", "year", "week", "display"]; // the words rows do not carry "moon"
const LABELS = [["iso_week", "isoWeek"], ["iso_weekday", "isoWeekday"], ["quarter_number", "quarterNumber"],
  ["week_of_quarter", "weekOfQuarter"], ["weekday_name", "weekdayName"], ["leap_week", "leapWeek"]];

test(`words: all ${vectors.words.length} rows, labels and every style, written and read back`, () => {
  let n = 0;
  for (const row of vectors.words) {
    const y = row.week_year, d = Number(row.day.slice(-3)); // the "day" style ends in the day number
    const L = emt.labels(y, d);
    const t = EMT.of(y, d);
    for (const [key, prop] of LABELS) {
      assert.strictEqual(L[prop], row[key], `${y}@${d} ${key}`);
      assert.strictEqual(t[prop], row[key], `${y}@${d} EMT.${prop}`);
      assert.strictEqual(t.labels[prop], row[key], `${y}@${d} EMT.labels.${prop}`);
    }
    for (const style of STYLES) {
      assert.strictEqual(emt.words(y, d, style), row[style], `${y}@${d} ${style}`);
      assert.strictEqual(t.words(style), row[style], `${y}@${d} EMT.words(${style})`);
      if (style !== "display") {
        assert.deepStrictEqual(emt.parseWords(row[style]), { weekYear: y, day: d }, row[style]);
        assert.ok(EMT.fromWords(row[style]).equals(t), row[style]);
      }
    }
    // "Autumn" is read as well as "Fall"
    if (row.season.includes(" of Fall ")) {
      assert.deepStrictEqual(emt.parseWords(row.season.replace(" of Fall ", " of Autumn ")), { weekYear: y, day: d });
    }
    n++;
  }
  assert.strictEqual(n, vectors.words.length);
  assert.ok(n >= 377);
});

test(`words_bad: all ${vectors.words_bad.length} strings are rejected`, () => {
  for (const s of vectors.words_bad) {
    assert.throws(() => emt.parseWords(s), EMTParseError, s);
    assert.throws(() => EMT.fromWords(s), EMTParseError, s);
  }
  assert.ok(vectors.words_bad.length >= 17);
});

test(`recur_quarter: all ${vectors.recur_quarter.length} rows`, () => {
  for (const r of vectors.recur_quarter) {
    assert.strictEqual(emt.nthWeekdayOfQuarter(r.week_year, r.quarter_number, r.n, r.iso_weekday), r.day,
      JSON.stringify(r));
  }
});

test(`recur_year: all ${vectors.recur_year.length} rows`, () => {
  for (const r of vectors.recur_year) {
    assert.strictEqual(emt.nthWeekdayOfYear(r.week_year, r.n, r.iso_weekday), r.day, JSON.stringify(r));
  }
});

test(`next_quarterly: all ${vectors.next_quarterly.length} rows (function and EMT method)`, () => {
  for (const r of vectors.next_quarterly) {
    const after = BigInt(r.after_unix_ns), next = BigInt(r.next_unix_ns);
    assert.strictEqual(emt.nextQuarterly(after, r.n, r.iso_weekday), next, JSON.stringify(r));
    assert.strictEqual(new EMT(after).nextQuarterly(r.n, r.iso_weekday).unixNs, next, JSON.stringify(r));
  }
});

test("the SPEC section 3a examples for 2026@346", () => {
  const t = EMT.parse("2026@346.534");
  assert.strictEqual(t.words("day"), "2026 day 346");
  assert.strictEqual(t.words(), "the 11th Thursday of Q4 2026");
  assert.strictEqual(t.words("year"), "the 50th Thursday of 2026");
  assert.strictEqual(t.words("week"), "Thursday of week 50, 2026");
  assert.strictEqual(t.words("display"), "Thursday · week 50 · Q4");
  assert.strictEqual(EMT.fromWords("the 1st Thursday of Spring 2026").date(), "2026@094");
  assert.strictEqual(emt.words(2026, 367, "quarter"), "leap Thursday 2026");
  assert.strictEqual(emt.words(2026, 367, "display"), "Thursday · leap week");
  assert.deepStrictEqual([1, 2, 3, 4].map((q) => emt.nthWeekdayOfQuarter(2031, q, 3, 1)), [14, 105, 196, 287]);
  assert.strictEqual(emt.nthWeekdayOfQuarter(2026, 4, -1, 5), emt.nthWeekdayOfQuarter(2026, 4, 13, 5));
});

test("labels and recurrences refuse out-of-range input", () => {
  assert.throws(() => emt.labels(2025, 364), RangeError); // 2025 is a short year
  assert.throws(() => emt.words(2026, 0, "month"), RangeError);
  for (const args of [[2026, 0, 1, 1], [2026, 5, 1, 1], [2026, 1, 0, 1], [2026, 1, 14, 1], [2026, 1, -14, 1],
    [2026, 1, 1, 0], [2026, 1, 1, 8]]) {
    assert.throws(() => emt.nthWeekdayOfQuarter(...args), RangeError, JSON.stringify(args));
  }
  assert.throws(() => emt.nthWeekdayOfYear(2025, 53, 1), RangeError); // 52 weeks
  assert.strictEqual(emt.nthWeekdayOfYear(2026, 53, 1), 364); // 53 weeks
  assert.strictEqual(emt.nthWeekdayOfYear(2026, -1, 7), 370);
  assert.throws(() => emt.nextQuarterly(0n, 0, 1), RangeError);
  assert.throws(() => emt.nextQuarterly(0, 1, 1), TypeError);
  assert.strictEqual(emt.ordinal(111), "111th");
  assert.strictEqual(emt.ordinal(122), "122nd");
});

test("the EMT class: quarterNumber/weekOfQuarter are 1-based and null in the leap week", () => {
  const t = EMT.of(2026, 346);
  assert.strictEqual(t.quarter, 3);
  assert.strictEqual(t.quarterNumber, 4);
  assert.strictEqual(t.week, 49);
  assert.strictEqual(t.isoWeek, 50);
  assert.strictEqual(t.weekOfQuarter, 11);
  const leap = EMT.of(2026, 364);
  assert.strictEqual(leap.quarter, 4);
  assert.strictEqual(leap.quarterNumber, null);
  assert.strictEqual(leap.weekOfQuarter, null);
});
