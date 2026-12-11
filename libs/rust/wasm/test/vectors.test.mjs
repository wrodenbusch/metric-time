// Runs the WebAssembly build against the shared vectors:  node --test test/
// (from libs/rust/wasm, after building pkg/emt.wasm; see README.md).
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { EmtError, load } from "../pkg/emt.mjs";

const v = JSON.parse(readFileSync(new URL("../../../../vectors/vectors.json", import.meta.url), "utf8"));
const emt = await load();
const DAY = 86400000000000n;

const rows = (key, n) => {
  assert.equal(v[key].length, n, `number of ${key} cases`);
  return v[key];
};
const throwsCode = (fn, codes) =>
  assert.throws(fn, (e) => e instanceof EmtError && [].concat(codes).includes(e.code));

test("instants: every row, field for field", () => {
  let viaDate = 0;
  for (const r of rows("instants", 6576)) {
    const ns = BigInt(r.unix_ns);
    assert.deepEqual(emt.fields(ns), {
      weekYear: r.week_year, day: r.day, nsOfDay: BigInt(r.ns_of_day), weekday: r.weekday, week: r.week,
      quarter: r.quarter, leapWeek: r.leap_week, longYear: r.long_year, mjdDay: r.mjd_day,
      isoWeek: r.week + 1, isoWeekday: r.weekday + 1, quarterNumber: r.leap_week ? null : r.quarter + 1,
      weekOfQuarter: r.leap_week ? null : Math.floor((r.day % 91) / 7) + 1,
      weekdayName: ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][r.weekday],
      moon: r.leap_week ? null : Math.floor(r.day / 28) + 1, dayOfMoon: r.leap_week ? null : (r.day % 28) + 1,
    }, r.unix_ns);
    const got = {
      date: emt.format(ns, { form: "date" }),
      stamp3: emt.format(ns, { precision: 3 }),
      stamp5: emt.format(ns),
      stamp9: emt.format(ns, { precision: 9 }),
      restricted3: emt.format(ns, { form: "restricted", precision: 3 }),
      url3: emt.format(ns, { form: "url", precision: 3 }),
      short3: emt.format(ns, { form: "short" }),
      time3: emt.format(ns, { form: "time" }),
      time5: emt.format(ns, { form: "time", precision: 5 }),
      clock3: emt.format(ns, { form: "clock" }),
      clock5: emt.format(ns, { form: "clock", precision: 5 }),
      mjd0: emt.format(ns, { form: "mjd", precision: 0 }),
      mjd3: emt.format(ns, { form: "mjd", precision: 3 }),
      mjd5: emt.format(ns, { form: "mjd" }),
    };
    for (const [key, text] of Object.entries(got)) assert.equal(text, r[key], `${key} of ${r.unix_ns}`);
    // Every parseable form names an interval that contains the instant.
    for (const [key, p] of [["date", 0], ["stamp3", 3], ["stamp5", 5], ["stamp9", 9], ["restricted3", 3], ["mjd0", 0], ["mjd3", 3], ["mjd5", 5]]) {
      const diff = ns - emt.parse(r[key]);
      assert.ok(diff >= 0n && diff * 10n ** BigInt(p) < DAY, `${r[key]} names an interval containing ${r.unix_ns}`);
    }
    throwsCode(() => emt.parse(r.url3), "syntax");
    assert.equal(emt.parseUrl(r.url3), emt.parse(r.stamp3));
    assert.ok(emt.parseTime(r.time5) <= BigInt(r.ns_of_day));
    assert.equal(emt.isStamp(r.stamp5), true);
    assert.equal(emt.isStamp(r.restricted3) || emt.isStamp(r.short3) || emt.isStamp(r.mjd3), false);
    // JavaScript's Date, where it can hold the instant (about +/-273,000 years): floored to the millisecond.
    const date = emt.toDate(ns);
    const back = emt.fromDate(date);
    assert.ok(ns - back >= 0n && ns - back < 1000000n, `Date round trip of ${r.unix_ns}`);
    assert.equal((date.getUTCDay() + 6) % 7, r.weekday, `Date weekday of ${r.unix_ns}`);
    viaDate++;
  }
  console.log(`instants: 6576 rows pass field-for-field, 0 skipped; ${viaDate} round-tripped through Date and checked against its weekday`);
});

test("parse_ok, parse_bad, parse_url_ok, time_ok, time_bad", () => {
  for (const c of rows("parse_ok", 29)) assert.equal(emt.parse(c.input), BigInt(c.unix_ns), c.input);
  for (const s of rows("parse_bad", 41)) throwsCode(() => emt.parse(s), ["syntax", "range"]);
  for (const c of rows("parse_url_ok", 3)) assert.equal(emt.parseUrl(c.input), BigInt(c.unix_ns), c.input);
  for (const c of rows("time_ok", 9)) assert.equal(emt.parseTime(c.input), BigInt(c.ns_of_day), c.input);
  for (const s of rows("time_bad", 17)) throwsCode(() => emt.parseTime(s), "syntax");
});

test("years and plus_years", () => {
  for (const c of rows("years", 863)) {
    const start = BigInt(c.start_unix_day) * DAY;
    const first = emt.fields(start);
    assert.deepEqual([first.weekYear, first.day, first.weekday, first.longYear], [c.week_year, 0, 0, c.length === 371]);
    const last = emt.fields(start + BigInt(c.length) * DAY - 1n);
    assert.deepEqual([last.weekYear, last.day, last.weekday], [c.week_year, c.length - 1, 6]);
    assert.equal(emt.fields(start + BigInt(c.length) * DAY).weekYear, c.week_year + 1);
  }
  for (const c of rows("plus_years", 9)) {
    const from = emt.parse(`${String(c.week_year).padStart(4, "0")}@${String(c.day).padStart(3, "0")}.534`);
    const to = emt.fields(emt.plusYears(from, c.years));
    assert.deepEqual([to.weekYear, to.day, to.nsOfDay], [c.result_week_year, c.result_day, 46137600000000n]);
    if (c.clamped) throwsCode(() => emt.plusYears(from, c.years, { strict: true }), "no_such_day");
    else assert.equal(emt.plusYears(from, c.years, { strict: true }), emt.plusYears(from, c.years));
  }
});

test("durations, duration_ok, duration_bad, duration_roundtrip", () => {
  for (const c of rows("durations", 9)) {
    const ns = BigInt(c.ns);
    assert.equal(emt.formatDuration(ns), c.d3);
    assert.equal(emt.formatDuration(ns, { precision: 6 }), c.d6);
    assert.equal(emt.formatDuration(ns, { unit: "md", precision: 1 }), c.md1);
    assert.equal(emt.formatDuration(ns, { unit: "md", precision: 0 }), c.md0);
    assert.equal(emt.formatDuration(ns, { unit: "ud", precision: 0 }), c.ud0);
  }
  for (const c of rows("duration_ok", 27)) assert.equal(emt.parseDuration(c.input), BigInt(c.ns), c.input);
  for (const s of rows("duration_bad", 26)) throwsCode(() => emt.parseDuration(s), "syntax");
  for (const c of rows("duration_roundtrip", 200)) {
    const ns = BigInt(c.ns);
    for (const [key, unit, precision] of [["d18", "d", 18], ["d14", "d", 14], ["md15", "md", 15], ["ud12", "ud", 12], ["d6", "d", 6]]) {
      assert.equal(emt.formatDuration(ns, { unit, precision }), c[key]);
      assert.equal(emt.parseDuration(c[key]), BigInt(c[`parsed_${key}`]), c[key]);
      if (key !== "d6") assert.equal(emt.parseDuration(c[key]), ns, `${c[key]} carries the duration exactly`);
    }
  }
});

test("roundtrip: the earliest nanosecond in the named interval", () => {
  for (const c of rows("roundtrip", 407)) {
    const ns = BigInt(c.unix_ns);
    for (const p of [12, 14, 18]) {
      const want = BigInt(c[`parsed${p}`]);
      assert.equal(emt.format(ns, { precision: p }), c[`stamp${p}`]);
      assert.equal(emt.format(ns, { form: "mjd", precision: p }), c[`mjd${p}`]);
      assert.equal(emt.parse(c[`stamp${p}`]), want);
      assert.equal(emt.parse(c[`mjd${p}`]), want);
      assert.equal(emt.format(want, { precision: p }), c[`stamp${p}`]);
      if (p >= 14) assert.equal(want, ns);
    }
    assert.equal(emt.format(ns, { form: "time", precision: 18 }), c.time18);
    assert.equal(emt.parseTime(c.time18), ((ns % DAY) + DAY) % DAY);
  }
});

test("spoken", () => {
  for (const c of rows("spoken", 1000)) assert.equal(emt.spoken(c.millidays), c.text);
  throwsCode(() => emt.spoken(1000), "range");
  throwsCode(() => emt.spoken(-1), "range");
  throwsCode(() => emt.spoken(2 ** 40), "range");
});

test("the JavaScript boundary: types, ranges, long and odd strings", () => {
  const t = emt.parse("2026@346.534");
  assert.equal(t, 1796906937600000000n);
  assert.throws(() => emt.format(1796906937600000000), TypeError); // a number cannot hold nanoseconds
  assert.throws(() => emt.parse(20260346), TypeError);
  throwsCode(() => emt.format(emt.MAX + 1n), "range");
  throwsCode(() => emt.format(1n << 130n), "range");
  assert.equal(emt.format(emt.MAX, { precision: 18 }), "999999999@363.999999999999988425");
  assert.equal(emt.format(emt.MIN, { form: "date" }), "-999999999@000");
  throwsCode(() => emt.format(t, { precision: 19 }), "precision");
  throwsCode(() => emt.format(t, { form: "time", precision: 2 }), "precision");
  throwsCode(() => emt.format(t, { precision: -1 }), "argument");
  throwsCode(() => emt.format(t, { precision: 2.5 }), "argument");
  throwsCode(() => emt.format(t, { form: "nonsense" }), "argument");
  throwsCode(() => emt.parse("2026@346." + "5".repeat(300)), "syntax"); // longer than the scratch buffer
  throwsCode(() => emt.parse("२०२६@३४६"), "syntax");
  throwsCode(() => emt.parse("2026@346\u0000"), "syntax");
  throwsCode(() => emt.parse("1000000000@000"), "range");
  assert.equal(emt.parseDuration("10µd"), 864000000n);
  // Date: exact in, floored out, also before 1970; 1 January 2027 is in week-year 2026.
  assert.equal(emt.toDate(t).toISOString(), "2026-12-10T12:48:57.600Z");
  assert.equal(emt.toDate(-1n).toISOString(), "1969-12-31T23:59:59.999Z");
  assert.equal(emt.format(emt.fromDate(new Date(Date.UTC(2027, 0, 1))), { form: "date" }), "2026@368");
  throwsCode(() => emt.fromDate(new Date(NaN)), "range");
  throwsCode(() => emt.toDate(emt.MAX), "range");
  assert.ok(emt.now() > t - 400n * DAY);
  // A stamp is not an e-mail address or a URL authority (SPEC section 4).
  for (const s of ["2026@346.534", "2026@046.534", "2026@100.5"]) {
    assert.equal(emt.isStamp(s), true);
  }
  // After "//" the URL parser reads a stamp as user@host: the specification's own example.
  const url = new URL("http://2026@046.534/");
  assert.deepEqual([url.username, url.hostname], ["2026", "38.0.2.22"]);
  for (const s of ["user@example.com", "a@b", "@346.534", "2025@364", "", null, 5]) assert.equal(emt.isStamp(s), false);
  assert.equal(emt.format(emt.parse("2026@046.534"), { form: "url", precision: 3 }), encodeURIComponent("2026@046.534"));
});

test("words: labels, every style, and reading back (SPEC 3a)", () => {
  for (const c of rows("words", 377)) {
    const day = Number(c.day.slice(-3));
    const ns = emt.parse(`${c.day.split(" ")[0]}@${c.day.slice(-3)}.5`);
    const f = emt.fields(ns);
    assert.deepEqual(
      [f.isoWeek, f.isoWeekday, f.quarterNumber, f.weekOfQuarter, f.weekdayName, f.leapWeek],
      [c.iso_week, c.iso_weekday, c.quarter_number, c.week_of_quarter, c.weekday_name, c.leap_week], c.day);
    for (const style of ["day", "quarter", "season", "year", "week", "display"]) {
      assert.equal(emt.wordsOfDay(c.week_year, day, { style }), c[style], `${style} ${c.day}`);
      assert.equal(emt.words(ns, { style }), c[style], `${style} ${c.day}`);
      if (style !== "display") assert.deepEqual(emt.parseWords(c[style]), { weekYear: c.week_year, day }, c[style]);
    }
  }
  assert.equal(emt.words(emt.parse("2026@346.534")), "the 11th Thursday of Q4 2026");
  throwsCode(() => emt.wordsOfDay(2025, 364), "range");
  throwsCode(() => emt.words(0n, { style: "Quarter" }), "argument");
});

test("words_bad: every string is rejected", () => {
  for (const s of rows("words_bad", 17)) throwsCode(() => emt.parseWords(s), ["syntax", "range"]);
});

test("recurrences: recur_quarter, recur_year, next_quarterly", () => {
  for (const c of rows("recur_quarter", 60))
    assert.equal(emt.nthWeekdayOfQuarter(c.week_year, c.quarter_number, c.n, c.iso_weekday), c.day, JSON.stringify(c));
  for (const c of rows("recur_year", 25))
    assert.equal(emt.nthWeekdayOfYear(c.week_year, c.n, c.iso_weekday), c.day, JSON.stringify(c));
  for (const c of rows("next_quarterly", 60))
    assert.equal(emt.nextQuarterly(BigInt(c.after_unix_ns), c.n, c.iso_weekday), BigInt(c.next_unix_ns), JSON.stringify(c));
  throwsCode(() => emt.nthWeekdayOfQuarter(2026, 4, 14, 1), "range");
  throwsCode(() => emt.nthWeekdayOfYear(2025, 53, 1), "range");
});

test("draft 7: spec version, units, duration_units", () => {
  assert.equal(v.spec_version, emt.SPEC_VERSION);
  for (const c of rows("units", 5)) assert.equal(emt[c.name], BigInt(c.ns), c.name);
  for (const c of rows("duration_units", 52)) {
    for (const [key, unit, precision] of [["dd0", "dd", 0], ["dd3", "dd", 3], ["dd13", "dd", 13], ["cd0", "cd", 0], ["cd2", "cd", 2], ["cd12", "cd", 12]]) {
      assert.equal(emt.formatDuration(BigInt(c.ns), { unit, precision }), c[key], `${key} ${c.ns}`);
      assert.equal(emt.parseDuration(c[key]), BigInt(c[`parsed_${key}`]), c[key]);
    }
  }
});

test("draft 7: duration_words, duration_words_ok, duration_words_bad", () => {
  for (const c of rows("duration_words", 50)) {
    for (const key of Object.keys(c)) {
      if (key === "ns") continue;
      const [first, second] = key.split("_");
      const opts = first === "auto"
        ? { style: second }
        : { style: first, unit: second.replace(/[0-9]+$/, ""), precision: Number(second.match(/[0-9]+$/)[0]) };
      assert.equal(emt.durationWords(BigInt(c.ns), opts), c[key], `${key} ${c.ns}`);
      emt.parseDurationWords(c[key]);
    }
  }
  for (const c of rows("duration_words_ok", 19)) assert.equal(emt.parseDurationWords(c.input), BigInt(c.ns), c.input);
  for (const s of rows("duration_words_bad", 24)) throwsCode(() => emt.parseDurationWords(s), ["syntax", "range"]);
});

test("draft 7: moons, moons_bad", () => {
  for (const c of rows("moons", 377)) {
    assert.equal(emt.wordsOfDay(c.week_year, c.day, { style: "moon" }), c.words);
    assert.deepEqual(emt.parseWords(c.words), { weekYear: c.week_year, day: c.day }, c.words);
    const f = emt.fields(emt.parse(`${c.week_year < 0 ? "-" : ""}${String(Math.abs(c.week_year)).padStart(4, "0")}@${String(c.day).padStart(3, "0")}`));
    assert.deepEqual([f.moon, f.dayOfMoon], [c.moon, c.day_of_moon], c.words);
  }
  for (const s of rows("moons_bad", 14)) throwsCode(() => emt.parseWords(s), ["syntax", "range"]);
});
