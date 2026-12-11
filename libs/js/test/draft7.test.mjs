// SPEC draft 7: units of duration (section 3b), durations in words, and moons (section 3a).
// Every row of the seven new sections of vectors/vectors.json, read from the file in full.
import assert from "node:assert/strict";
import { test } from "node:test";
import * as emt from "../dist/esm/index.js";
import { vectors } from "./helpers.mjs";

const { EMT, Duration, EMTParseError } = emt;

test(`units: all ${vectors.units.length} constants, as bigint nanoseconds and as Duration`, () => {
  assert.strictEqual(vectors.units.length, 5);
  assert.deepStrictEqual(emt.DURATION_UNITS.map((u) => [u.name, u.symbol, u.ns]),
    vectors.units.map((u) => [u.name, u.symbol, BigInt(u.ns)]));
  for (const u of vectors.units) {
    assert.strictEqual(emt[u.name], BigInt(u.ns), u.name);
    assert.strictEqual(typeof emt[u.name], "bigint");
    assert.strictEqual(Duration[u.name].ns, BigInt(u.ns), `Duration.${u.name}`);
    assert.strictEqual(emt.parseDuration("1" + u.symbol), BigInt(u.ns));
  }
  assert.strictEqual(Duration.of({ decidays: 1, centidays: 2 }).ns, emt.DECIDAY + 2n * emt.CENTIDAY);
});

test(`duration_units: all ${vectors.duration_units.length} rows, formatted in dd and cd and read back`, () => {
  let n = 0;
  for (const row of vectors.duration_units) {
    const ns = BigInt(row.ns);
    for (const [key, unit, p] of [["dd0", "dd", 0], ["dd3", "dd", 3], ["dd13", "dd", 13],
      ["cd0", "cd", 0], ["cd2", "cd", 2], ["cd12", "cd", 12]]) {
      assert.strictEqual(emt.formatDuration(ns, unit, p), row[key], `${row.ns} ${key}`);
      assert.strictEqual(new Duration(ns).format(unit, p), row[key], `${row.ns} Duration ${key}`);
      assert.strictEqual(emt.parseDuration(row[key]), BigInt(row["parsed_" + key]), `${row[key]}`);
      n++;
    }
  }
  assert.strictEqual(n, vectors.duration_units.length * 6);
  assert.strictEqual(emt.formatDuration(emt.CENTIDAY * 2n), "0.020d"); // the default output is unchanged
});

const DW_KEYS = Object.keys(vectors.duration_words[0]).filter((k) => k !== "ns");

test(`duration_words: all ${vectors.duration_words.length} rows × ${DW_KEYS.length} forms`, () => {
  let n = 0;
  for (const row of vectors.duration_words) {
    const ns = BigInt(row.ns);
    for (const key of DW_KEYS) {
      let got;
      if (key.startsWith("auto_")) {
        const style = key.slice(5);
        got = emt.durationWords(ns, "auto", style);
        assert.strictEqual(new Duration(ns).words("auto", style), row[key]);
        if (style === "short") assert.strictEqual(emt.durationWords(ns), row[key]); // the defaults
      } else {
        const m = /^(short|formal)_([a-z]+?)([0-9]+)$/.exec(key);
        assert.ok(m, key);
        got = emt.durationWords(ns, m[2], m[1], Number(m[3]));
        assert.strictEqual(new Duration(ns).words(m[2], m[1], Number(m[3])), row[key]);
      }
      assert.strictEqual(got, row[key], `${row.ns} ${key}`);
      // what is written reads back as the earliest instant of the interval, like parseDuration
      const sym = /^-?[0-9.]+ (.*)$/.exec(got)[1];
      const back = emt.parseDurationWords(got);
      assert.strictEqual(emt.durationWords(back, key.startsWith("auto_") ? autoSym(sym) : /_([a-z]+?)[0-9]/.exec(key)[1],
        key.startsWith("formal") || key === "auto_formal" ? "formal" : "short",
        (got.split(" ")[0].split(".")[1] ?? "").length), got);
      n++;
    }
  }
  assert.strictEqual(n, vectors.duration_words.length * DW_KEYS.length);
});

function autoSym(word) {
  return { day: "d", days: "d", deci: "dd", deciday: "dd", decidays: "dd", centi: "cd", centiday: "cd", centidays: "cd",
    milli: "md", milliday: "md", millidays: "md", micro: "ud", microday: "ud", microdays: "ud" }[word];
}

test(`duration_words_ok: all ${vectors.duration_words_ok.length}; duration_words_bad: all ${vectors.duration_words_bad.length} rejected`, () => {
  for (const c of vectors.duration_words_ok) {
    assert.strictEqual(emt.parseDurationWords(c.input), BigInt(c.ns), c.input);
    assert.strictEqual(Duration.parseWords(c.input).ns, BigInt(c.ns), c.input);
  }
  for (const s of vectors.duration_words_bad) {
    assert.throws(() => emt.parseDurationWords(s), EMTParseError, JSON.stringify(s));
    assert.throws(() => Duration.parseWords(s), RangeError, JSON.stringify(s));
  }
  assert.ok(vectors.duration_words_ok.length >= 19 && vectors.duration_words_bad.length >= 24);
});

test("the SPEC section 3b examples", () => {
  const MIN = 60_000_000_000n;
  assert.strictEqual(emt.durationWords(30n * MIN), "2 centi");
  assert.strictEqual(emt.durationWords(180n * MIN), "1 deci");
  assert.strictEqual(emt.durationWords(36n * 60n * MIN), "1 day");
  assert.strictEqual(emt.durationWords(36n * 60n * MIN, "d", "short", 1), "1.5 days");
  assert.strictEqual(emt.durationWords(emt.DAY, "d", "formal", 1), "1.0 days");
  assert.strictEqual(emt.durationWords(-2n * emt.CENTIDAY, "auto", "formal"), "-2 centidays");
  assert.strictEqual(Duration.parse("2cd").words(), "2 centi");
  assert.throws(() => emt.durationWords(1n, "h"), RangeError);
  assert.throws(() => emt.durationWords(1n, "auto", "casual"), RangeError);
  assert.throws(() => emt.durationWords(1, "auto"), TypeError);
});

test(`moons: all ${vectors.moons.length} rows (labels, EMT getters, words, read back); moons_bad: all ${vectors.moons_bad.length} rejected`, () => {
  for (const row of vectors.moons) {
    const L = emt.labels(row.week_year, row.day);
    const t = EMT.of(row.week_year, row.day);
    assert.deepStrictEqual([L.moon, L.dayOfMoon], [row.moon, row.day_of_moon], `${row.week_year}@${row.day}`);
    assert.deepStrictEqual([t.moon, t.dayOfMoon], [row.moon, row.day_of_moon]);
    assert.strictEqual(emt.words(row.week_year, row.day, "moon"), row.words);
    assert.strictEqual(t.words("moon"), row.words);
    assert.deepStrictEqual(emt.parseWords(row.words), { weekYear: row.week_year, day: row.day }, row.words);
  }
  for (const s of vectors.moons_bad) {
    assert.throws(() => emt.parseWords(s), EMTParseError, JSON.stringify(s));
  }
  assert.ok(vectors.moons.length >= 377 && vectors.moons_bad.length >= 14);
  assert.strictEqual(EMT.parse("2026@094").words("moon"), "moon 4, day 11, 2026");
  assert.strictEqual(EMT.parse("2026@346").words("moon"), "moon 13, day 11, 2026");
  assert.strictEqual(EMT.parse("2026@367").words("moon"), "leap Thursday 2026");
});
