'use strict';
// Runs the shipped Apps Script source (../Code.gs, unchanged) under Node against the whole of
// vectors/vectors.json.   node --test libs/spreadsheets/google-sheets/test/emt.test.js
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const SOURCE = path.join(__dirname, '..', 'Code.gs');
const G = require(SOURCE);
const EMT = G.EMT;
const VECTORS = process.env.EMT_VECTORS || path.join(__dirname, '..', '..', '..', '..', 'vectors', 'vectors.json');
const V = JSON.parse(fs.readFileSync(VECTORS, 'utf8'));

const D = 86400000000000n;
const fdiv = (a, b) => { const q = a / b; return (a % b !== 0n && ((a < 0n) !== (b < 0n))) ? q - 1n : q; };
const MAX_DATE_MS = 8640000000000000n;

test('the vectors are complete (section sizes pinned)', () => {
  assert.equal(V.spec_version, '1.0-draft5');
  const want = { instants: 6576, parse_ok: 29, parse_bad: 41, parse_url_ok: 3, time_ok: 9, time_bad: 17, years: 863,
    plus_years: 9, durations: 9, roundtrip: 407, duration_ok: 17, duration_bad: 20, duration_roundtrip: 200, spoken: 1000 };
  for (const [k, n] of Object.entries(want)) assert.equal(V[k].length, n, k);
});

test('core: every instant, field for field, at nanosecond resolution (none skipped)', () => {
  let n = 0;
  for (const r of V.instants) {
    const ns = BigInt(r.unix_ns);
    const f = EMT.fields(ns);
    assert.deepEqual(
      [f.week_year, f.day, String(f.ns_of_day), f.weekday, f.week, f.quarter, f.leap_week, f.long_year, f.mjd_day],
      [r.week_year, r.day, r.ns_of_day, r.weekday, r.week, r.quarter, r.leap_week, r.long_year, r.mjd_day], r.unix_ns);
    assert.deepEqual({
      date: EMT.formatStamp(ns, 0), stamp3: EMT.formatStamp(ns, 3), stamp5: EMT.formatStamp(ns), stamp9: EMT.formatStamp(ns, 9),
      restricted3: EMT.formatRestricted(ns, 3), url3: EMT.formatUrl(ns, 3), short3: EMT.formatShort(ns),
      time3: EMT.formatTime(ns), time5: EMT.formatTime(ns, 5), clock3: EMT.formatClock(ns), clock5: EMT.formatClock(ns, 5),
      mjd0: EMT.formatMjd(ns, 0), mjd3: EMT.formatMjd(ns, 3), mjd5: EMT.formatMjd(ns),
    }, {
      date: r.date, stamp3: r.stamp3, stamp5: r.stamp5, stamp9: r.stamp9, restricted3: r.restricted3, url3: r.url3,
      short3: r.short3, time3: r.time3, time5: r.time5, clock3: r.clock3, clock5: r.clock5, mjd0: r.mjd0, mjd3: r.mjd3, mjd5: r.mjd5,
    }, r.unix_ns);
    assert.equal(EMT.toUnixNs(r.week_year, r.day, r.ns_of_day), ns);
    assert.equal(EMT.parse(EMT.formatStamp(ns, 14)), ns);
    assert.equal(EMT.parse(EMT.formatMjd(ns, 14)), ns);
    assert.equal(EMT.parse(r.date), ns - BigInt(r.ns_of_day));
    n++;
  }
  assert.equal(n, 6576);
});

test('Sheets functions on Date cells: every instant, floored to the millisecond a Date can hold', () => {
  // A JavaScript Date (what Apps Script receives for a date-time cell) has millisecond resolution
  // and a range of +-8.64e15 ms. Every vector instant is inside that range; 2767 are whole
  // milliseconds. For the others the Date is the instant floored to the millisecond, which cannot
  // cross a boundary of any form of 5 digits or fewer, so those forms are compared on every row
  // and the 9-digit stamp only on the whole-millisecond rows.
  let all = 0, outOfRange = 0, wholeMs = 0;
  for (const r of V.instants) {
    const ns = BigInt(r.unix_ns);
    const ms = fdiv(ns, 1000000n);
    if (ms > MAX_DATE_MS || ms < -MAX_DATE_MS) { outOfRange++; continue; }
    const date = new Date(Number(ms));
    assert.equal(BigInt(date.getTime()), ms);
    all++;
    assert.deepEqual([
      G.EMT_WEEK_YEAR(date), G.EMT_DAY(date), G.EMT_WEEKDAY(date), G.EMT_WEEK(date), G.EMT_QUARTER(date),
      G.EMT_LEAP_WEEK(date), G.EMT_LONG_YEAR(date), G.EMT_MJD_DAY(date),
      G.EMT_DATE(date), G.EMT_STAMP(date, 3), G.EMT_STAMP(date), G.EMT_STAMP(date, 0), G.EMT_RESTRICTED(date, 3), G.EMT_URL(date, 3),
      G.EMT_SHORT(date), G.EMT_TIME(date), G.EMT_TIME(date, 5), G.EMT_CLOCK(date), G.EMT_CLOCK(date, 5),
      G.EMT_MJD(date, 0), G.EMT_MJD(date, 3), G.EMT_MJD(date),
    ], [
      r.week_year, r.day, r.weekday, r.week, r.quarter, r.leap_week, r.long_year, r.mjd_day,
      r.date, r.stamp3, r.stamp5, r.date, r.restricted3, r.url3, r.short3, r.time3, r.time5, r.clock3, r.clock5,
      r.mjd0, r.mjd3, r.mjd5,
    ], r.unix_ns);
    assert.equal(G.EMT_UNIX_MS(date), Number(ms));
    // a stamp of 8 or more digits names an interval shorter than a millisecond: back to the same Date
    assert.equal(G.EMT_PARSE(G.EMT_STAMP(date, 8)).getTime(), date.getTime());
    assert.equal(G.EMT_PARSE(G.EMT_MJD(date, 18)).getTime(), date.getTime());
    if (ns % 1000000n === 0n) {
      wholeMs++;
      assert.equal(G.EMT_STAMP(date, 9), r.stamp9);
    }
  }
  assert.equal(outOfRange, 0, 'rows outside the range of a Date');
  assert.equal(all, 6576);
  assert.equal(wholeMs, 2767, 'rows that are whole milliseconds');
});

test('parse_ok, parse_url_ok, parse_bad', () => {
  for (const c of V.parse_ok) {
    assert.equal(String(EMT.parse(c.input)), c.unix_ns, c.input);
    assert.equal(EMT.isValid(c.input), true);
    assert.equal(G.EMT_IS_VALID(c.input), true);
    // EMT_PARSE: the same instant whenever it is a whole millisecond
    if (BigInt(c.unix_ns) % 1000000n === 0n) assert.equal(BigInt(G.EMT_PARSE(c.input).getTime()) * 1000000n, BigInt(c.unix_ns), c.input);
  }
  for (const c of V.parse_url_ok) {
    assert.equal(String(EMT.parseUrl(c.input)), c.unix_ns, c.input);
    assert.equal(BigInt(G.EMT_PARSE(c.input).getTime()) * 1000000n, BigInt(c.unix_ns), c.input);
  }
  let rejected = 0;
  for (const s of V.parse_bad) {
    assert.throws(() => EMT.parse(s), /EMT:/, JSON.stringify(s));
    assert.equal(EMT.isValid(s), false);
    // EMT_PARSE also accepts the %40 spelling (it is a parse_url); everything else in the list must fail.
    // A blank cell stays blank rather than failing.
    if (s === '') assert.equal(G.EMT_PARSE(s), '');
    else if (s === '2026%40346.534') assert.ok(G.EMT_PARSE(s) instanceof Date);
    else assert.throws(() => G.EMT_PARSE(s), /EMT:/, JSON.stringify(s));
    rejected++;
  }
  assert.equal(rejected, 41);
});

test('time_ok, time_bad', () => {
  for (const c of V.time_ok) {
    assert.equal(String(EMT.parseTime(c.input)), c.ns_of_day, c.input);
    assert.equal(G.EMT_PARSE_TIME(c.input, 'ns'), c.ns_of_day);
    assert.equal(G.EMT_PARSE_TIME(c.input), Number(c.ns_of_day) / 86400e9);
  }
  for (const s of V.time_bad) {
    assert.throws(() => EMT.parseTime(s), /EMT:/, JSON.stringify(s));
    if (s !== '') assert.throws(() => G.EMT_PARSE_TIME(s), /EMT:/, JSON.stringify(s));
  }
});

test('roundtrip: 407 rows at 12, 14 and 18 digits, at nanosecond and at millisecond resolution', () => {
  let cases = 0, msCases = 0, msFloor = 0;
  for (const r of V.roundtrip) {
    const ns = BigInt(r.unix_ns);
    for (const p of [12, 14, 18]) {
      const stamp = r['stamp' + p], mjd = r['mjd' + p], parsed = r['parsed' + p];
      assert.equal(EMT.formatStamp(ns, p), stamp);
      assert.equal(EMT.formatMjd(ns, p), mjd);
      assert.equal(String(EMT.parse(stamp)), parsed, stamp);
      assert.equal(String(EMT.parse(mjd)), parsed, mjd);
      assert.equal(String(EMT.parse(EMT.formatRestricted(ns, p))), parsed);
      assert.equal(String(EMT.parseUrl(EMT.formatUrl(ns, p))), parsed);
      assert.equal(EMT.formatStamp(EMT.parse(stamp), p), stamp);
      assert.equal(EMT.formatMjd(EMT.parse(mjd), p), mjd);
      cases++;
      // EMT_PARSE works at the resolution of a spreadsheet date: the earliest MILLISECOND inside the
      // written interval, else the floor of its start. The expected value is derived here from the
      // digits: the interval is [a, a + D) in units of ns/scale.
      const [head, frac] = stamp.split('.');
      const scale = 10n ** BigInt(p);
      const a = EMT.parse(head) * scale + BigInt(frac) * D;
      const step = scale * 1000000n;
      const c = -fdiv(-a, step) * 1000000n;
      const inside = c * scale < a + D;
      const expectedMs = (inside ? c : c - 1000000n) / 1000000n;
      if (!inside) msFloor++;
      assert.equal(BigInt(G.EMT_PARSE(stamp).getTime()), expectedMs, stamp);
      assert.equal(BigInt(G.EMT_PARSE(mjd).getTime()), expectedMs, mjd);
      assert.equal(BigInt(G.EMT_UNIX_MS(stamp)), expectedMs, stamp);
      if (BigInt(parsed) % 1000000n === 0n) assert.equal(expectedMs * 1000000n, BigInt(parsed));
      msCases++;
    }
    assert.equal(EMT.formatTime(ns, 18), r.time18);
    assert.equal(EMT.parseTime(r.time18), EMT.fields(ns).ns_of_day);
  }
  assert.equal(cases, 1221);
  assert.equal(msCases, 1221);
  assert.ok(msFloor > 0, 'some intervals hold no millisecond, so the floor branch is exercised');
});

test('years and plus_years', () => {
  for (const y of V.years) {
    assert.equal(EMT.yearStart(y.week_year), y.start_unix_day);
    assert.equal(EMT.yearLength(y.week_year), y.length);
    assert.equal(EMT.isLongYear(y.week_year), y.length === 371);
  }
  for (const c of V.plus_years) {
    const t = EMT.toUnixNs(c.week_year, c.day, 12345);
    assert.equal(EMT.plusYears(t, c.years), EMT.toUnixNs(c.result_week_year, c.result_day, 12345));
    if (c.clamped) assert.throws(() => EMT.plusYears(t, c.years, true), /no such day/);
    else assert.equal(EMT.plusYears(t, c.years, true), EMT.plusYears(t, c.years));
  }
});

test('durations, duration_ok, duration_bad, duration_roundtrip', () => {
  for (const c of V.durations) {
    assert.deepEqual([EMT.formatDuration(c.ns), EMT.formatDuration(c.ns, 'd', 6), EMT.formatDuration(c.ns, 'md', 1),
      EMT.formatDuration(c.ns, 'md', 0), EMT.formatDuration(c.ns, 'ud', 0), EMT.formatDuration(c.ns, 'µd', 0)],
    [c.d3, c.d6, c.md1, c.md0, c.ud0, c.ud0], c.ns);
  }
  for (const c of V.duration_ok) {
    assert.equal(String(EMT.parseDuration(c.input)), c.ns, c.input);
    assert.equal(G.EMT_PARSE_DURATION(c.input, 'ns'), c.ns);
    assert.equal(G.EMT_PARSE_DURATION(c.input), Number(c.ns) / 86400e9);
  }
  for (const s of V.duration_bad) {
    assert.throws(() => EMT.parseDuration(s), /EMT:/, JSON.stringify(s));
    if (s !== '') assert.throws(() => G.EMT_PARSE_DURATION(s), /EMT:/, JSON.stringify(s));
  }
  const forms = { d18: ['d', 18], d14: ['d', 14], md15: ['md', 15], ud12: ['ud', 12], d6: ['d', 6] };
  let n = 0;
  for (const r of V.duration_roundtrip) {
    for (const [k, [unit, p]] of Object.entries(forms)) {
      assert.equal(EMT.formatDuration(r.ns, unit, p), r[k]);
      assert.equal(String(EMT.parseDuration(r[k])), r['parsed_' + k], r[k]);
      assert.equal(EMT.formatDuration(EMT.parseDuration(r[k]), unit, p), r[k]);
      if (k !== 'd6') assert.equal(r['parsed_' + k], r.ns);
      n++;
    }
  }
  assert.equal(n, 1000);
});

test('spoken: all 1000 forms', () => {
  for (const r of V.spoken) {
    assert.equal(EMT.spoken(r.millidays), r.text);
    assert.equal(G.EMT_SPOKEN(r.millidays), r.text);
  }
  assert.equal(G.EMT_SPOKEN(new Date(Date.UTC(2026, 11, 10, 12, 48, 57, 600))), 'five thirty-four E M T');
  assert.equal(G.EMT_SPOKEN('2026@346.534999'), 'five thirty-four E M T', 'truncated, never rounded');
  for (const bad of [-1, 1000, 5.5]) assert.throws(() => G.EMT_SPOKEN(bad), /EMT:/);
});

test('custom functions: single cells, ranges, blanks, serial numbers, stamps as input', () => {
  const noon = new Date(Date.UTC(2026, 11, 10, 12, 48, 57, 600));
  assert.equal(G.EMT_STAMP(noon, 3), '2026@346.534');
  assert.equal(G.EMT_STAMP(noon), '2026@346.53400');
  assert.equal(G.EMT_TIME(noon), '534emt');
  assert.equal(G.EMT_MJD(noon, 3), 'mjd61384.534');
  assert.equal(G.EMT_DATE(new Date(Date.UTC(2027, 0, 1))), '2026@368', '1 January 2027 is still week-year 2026');
  assert.equal(G.EMT_WEEK_YEAR(new Date(Date.UTC(2027, 0, 1))), 2026);

  // a range arrives as a 2-D array and a 2-D array of the same shape goes back; blank cells stay blank
  const range = [[noon, ''], [new Date(Date.UTC(2027, 0, 1)), null]];
  assert.deepEqual(G.EMT_STAMP(range, 3), [['2026@346.534', ''], ['2026@368.000', '']]);
  assert.deepEqual(G.EMT_WEEK_YEAR(range), [[2026, ''], [2026, '']]);
  assert.deepEqual(G.EMT_DAY([[noon]]), [[346]]);
  assert.deepEqual(G.EMT_PARSE([['2026@346.534'], ['']]).map((row) => row.map((v) => (v === '' ? '' : v.getTime()))),
    [[noon.getTime()], ['']]);
  assert.deepEqual(G.EMT_SPOKEN([[534, noon, '']]), [['five thirty-four E M T', 'five thirty-four E M T', '']]);
  assert.deepEqual(G.EMT_IS_STAMP([['2026@346.534', 'someone@example.com', '']]), [[true, false, '']]);
  assert.equal(G.EMT_STAMP(''), '', 'a single blank cell gives blank');

  // a number is a serial day number read as UTC (day 0 = 1899-12-30), to the nearest millisecond
  const serial = 25569 + noon.getTime() / 86400000;
  assert.equal(G.EMT_STAMP(serial, 3), '2026@346.534');
  assert.equal(G.EMT_UNIX_MS(serial), noon.getTime());
  assert.equal(G.EMT_STAMP(25569, 3), '1970@003.000');
  assert.equal(G.EMT_STAMP(0, 0), '1899@362', 'serial 0 is 1899-12-30');
  // text is parsed as a stamp, so the field functions also work on stamps
  assert.equal(G.EMT_WEEK_YEAR('2026@346.534'), 2026);
  assert.equal(G.EMT_TIME('mjd61384.534'), '534emt');
  assert.equal(G.EMT_RESTRICTED('2026@346.534', 3), '2026emt346.534');
  assert.equal(G.EMT_URL(noon, 3), '2026%40346.534');
  assert.equal(G.EMT_PARSE('2026%40346.534').getTime(), noon.getTime());
  assert.equal(G.EMT_PARSE('2026emt346.534').getTime(), noon.getTime());

  // every result that is text is a plain string, numbers are numbers, EMT_PARSE gives a Date
  assert.equal(typeof G.EMT_STAMP(noon), 'string');
  assert.equal(typeof G.EMT_DAY(noon), 'number');
  assert.ok(G.EMT_PARSE('2026@346.534') instanceof Date);
});

test('custom functions: errors', () => {
  const noon = new Date(Date.UTC(2026, 11, 10, 12));
  assert.throws(() => G.EMT_STAMP(noon, 19), /digits/);
  assert.throws(() => G.EMT_STAMP(noon, -1), /digits/);
  assert.throws(() => G.EMT_STAMP(noon, 2.5), /digits/);
  assert.throws(() => G.EMT_STAMP(noon, '3'), /digits/);
  assert.throws(() => G.EMT_STAMP(noon, [[3]]), /not a range/);
  assert.throws(() => G.EMT_TIME(noon, 2), /digits/);
  assert.throws(() => G.EMT_CLOCK(noon, 0), /digits/);
  assert.throws(() => G.EMT_STAMP(new Date(NaN)), /invalid date/);
  assert.throws(() => G.EMT_STAMP(true), /expected a date-time/);
  assert.throws(() => G.EMT_STAMP('2026-12-10'), /EMT:/, 'ISO text is not silently accepted');
  assert.throws(() => G.EMT_STAMP(Infinity), /EMT:/);
  assert.throws(() => G.EMT_STAMP(1e12), /out of range/);
  assert.throws(() => G.EMT_PARSE(61384.534), /needs text/, 'a bare number is never a stamp');
  assert.throws(() => G.EMT_PARSE('2025@364'), /does not exist/, '2025 is a short year');
  assert.throws(() => G.EMT_PARSE('1234567890@000'), /out of range/);
  assert.throws(() => G.EMT_PARSE('300000@000'), /range of a spreadsheet date/);
  assert.throws(() => G.EMT_STAMP([[noon, 'nonsense']]), /EMT:/, 'one bad cell fails the whole range');
  assert.throws(() => G.EMT_PARSE_TIME('534emt', 'seconds'), /"days" or "ns"/);
  assert.throws(() => G.EMT_DURATION('1'), /number of days/);
  assert.throws(() => G.EMT_DURATION(new Date(0)), /number of days/);
  assert.throws(() => G.EMT_DURATION(1, 'cd'), /unknown duration unit/);
});

test('durations in the sheet are numbers of days', () => {
  assert.equal(G.EMT_DURATION(0.0625), '0.062d');
  assert.equal(G.EMT_DURATION(0.0625, 'md', 1), '62.5md');
  assert.equal(G.EMT_DURATION(0.0625, 'ud', 0), '62500ud');
  assert.equal(G.EMT_DURATION(-1.5, 'd', 1), '-1.5d');
  assert.deepEqual(G.EMT_DURATION([[1, 7, '']], 'd', 0), [['1d', '7d', '']]);
  assert.equal(G.EMT_PARSE_DURATION('62.5md'), 0.0625);
  assert.equal(G.EMT_PARSE_DURATION('-1.5d'), -1.5);
  assert.equal(G.EMT_PARSE_DURATION('62.5md', 'ns'), '5400000000000');
  assert.deepEqual(G.EMT_PARSE_DURATION([['1d', '10ud']]), [[1, 0.00001]]);
});

test('EMT_NOW reads the clock and returns a stamp', () => {
  assert.match(G.EMT_NOW(), /^[0-9]{4}@[0-9]{3}\.[0-9]{5}$/);
  assert.match(G.EMT_NOW(0), /^[0-9]{4}@[0-9]{3}$/);
  const before = Date.now();
  const got = G.EMT_PARSE(G.EMT_NOW(9)).getTime();
  assert.ok(got >= before - 1 && got <= Date.now() + 1);
});

test('SPEC section 4: stamps are recognised as stamps, and are not e-mail addresses to this script', () => {
  for (const s of ['2026@346.534', '2026@046.534', '2026@100.5']) {
    assert.equal(EMT.isStamp(s), true, s);
    assert.equal(G.EMT_IS_STAMP(s), true, s);
  }
  for (const s of ['user@example.com', '2026@example.com', 'a@346.534', '2026@346.534.com', '@346.534', '2026emt346.534', '2026@346\n']) {
    assert.equal(EMT.isStamp(s), false, JSON.stringify(s));
  }
  // The script contains no e-mail, URL or mention handling of its own that could misclassify one.
  const src = fs.readFileSync(SOURCE, 'utf8');
  assert.ok(!/mailto:|MailApp|GmailApp|UrlFetchApp|HYPERLINK/.test(src));
});

test('naming and help: no bare year, every public function is a documented custom function', () => {
  const src = fs.readFileSync(SOURCE, 'utf8');
  const names = Object.keys(G).filter((k) => k !== 'EMT');
  assert.equal(names.length, 25);
  assert.ok(!names.includes('EMT_YEAR') && !/function EMT_YEAR\b/.test(src));
  assert.ok(!Object.keys(EMT).some((k) => /^year$/i.test(k)));
  const declared = [...src.matchAll(/^function (EMT_[A-Z_]+)\(/gm)].map((m) => m[1]);
  assert.deepEqual(declared.slice().sort(), names.slice().sort(), 'every top-level EMT_* function is exported to the tests');
  for (const name of declared) {
    const at = src.indexOf('function ' + name + '(');
    const doc = src.slice(src.lastIndexOf('/**', at), at);
    assert.ok(doc.includes('@customfunction') && doc.includes('@return') && doc.trim().endsWith('*/'), name + ' has JSDoc with @customfunction');
  }
  // helpers are private to Apps Script (trailing underscore), so Sheets does not offer them as functions
  const helpers = [...src.matchAll(/^function (emt[A-Za-z]+_?)\(/gm)].map((m) => m[1]);
  assert.ok(helpers.length > 0 && helpers.every((h) => h.endsWith('_')));
  assert.ok(/[^\x00-\x7f]/.test(src) === false, 'the source is pure ASCII, so pasting cannot corrupt it');
});
