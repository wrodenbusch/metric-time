/**
 * Earth Metric Time for Google Sheets: custom functions (EMT_STAMP, EMT_PARSE, ...).
 *
 * Install: Extensions -> Apps Script, replace the contents of Code.gs with this file, save,
 * and set both the spreadsheet time zone (File -> Settings) and the script time zone
 * (appsscript.json) to UTC. See README.md.
 *
 * Layout: the object EMT below is the whole logic, in plain JavaScript with BigInt and no
 * dependencies; it is the part that is unit-tested under Node against vectors/vectors.json
 * (this very file is loaded by the tests). The EMT_* functions after it are thin wrappers
 * for Sheets: they accept one cell or a range and convert cell values to an instant.
 *
 * Specification 1.0 draft 7. https://earthmetrictime.org
 * Source: https://github.com/wrodenbusch/metric-time (libs/spreadsheets/google-sheets)
 * SPDX-License-Identifier: MIT OR Apache-2.0 (see LICENSE-MIT and LICENSE-APACHE there)
 *
 * The year number is the ISO 8601 week-numbering year, so it is always called week_year.
 * There is deliberately no EMT_YEAR. Day numbers count from 0. Weeks, weekdays and quarters
 * exist twice: from 0 for arithmetic (EMT_WEEK, EMT_WEEKDAY, EMT_QUARTER) and from 1 for
 * display (EMT_ISO_WEEK, EMT_ISO_WEEKDAY, EMT_QUARTER_NUMBER, EMT_WEEK_OF_QUARTER).
 */

var EMT = (function () {
  'use strict';

  var NS_PER_DAY = 86400000000000n;
  var MS_PER_DAY = 86400000n;
  var MJD_UNIX_EPOCH = 40587n;
  var MAX_FRACTION_DIGITS = 18;

  // ---------- integers: FLOOR division (BigInt / and % truncate toward zero) ----------

  function fdiv(a, b) {
    var q = a / b;
    return (a % b !== 0n && ((a < 0n) !== (b < 0n))) ? q - 1n : q;
  }

  function fmod(a, b) {
    var r = a % b;
    return (r !== 0n && ((r < 0n) !== (b < 0n))) ? r + b : r;
  }

  function pow10(p) {
    return 10n ** BigInt(p);
  }

  function pad(value, width) {
    var s = String(value);
    while (s.length < width) s = '0' + s;
    return s;
  }

  // An integer as BigInt: a BigInt, a safe integer Number or a decimal string. Never a fraction.
  function toBig(v, what) {
    if (typeof v === 'bigint') return v;
    if (typeof v === 'number' && Number.isSafeInteger(v)) return BigInt(v);
    if (typeof v === 'string' && /^-?[0-9]+$/.test(v)) return BigInt(v);
    throw new Error('EMT: ' + (what || 'value') + ' must be an integer');
  }

  function precision(p, def, min) {
    if (p === undefined || p === null || p === '') return def;
    if (typeof p !== 'number' || !Number.isInteger(p) || p < min || p > MAX_FRACTION_DIGITS) {
      throw new Error('EMT: digits must be a whole number from ' + min + ' to ' + MAX_FRACTION_DIGITS);
    }
    return p;
  }

  // ---------- calendar ----------

  function daysFromCivil(y, m, d) {
    y -= (m <= 2n) ? 1n : 0n;
    var era = fdiv(y, 400n);
    var yoe = y - era * 400n;
    var doy = (153n * (m + (m > 2n ? -3n : 9n)) + 2n) / 5n + d - 1n;
    var doe = yoe * 365n + yoe / 4n - yoe / 100n + doy;
    return era * 146097n + doe - 719468n;
  }

  function civilYear(unixDay) {
    var z = unixDay + 719468n;
    var era = fdiv(z, 146097n);
    var doe = z - era * 146097n;
    var yoe = (doe - doe / 1460n + doe / 36524n - doe / 146096n) / 365n;
    var doy = doe - (365n * yoe + yoe / 4n - yoe / 100n);
    var mp = (5n * doy + 2n) / 153n;
    var m = mp + (mp < 10n ? 3n : -9n);
    return yoe + era * 400n + (m <= 2n ? 1n : 0n);
  }

  function weekdayOfUnixDay(unixDay) {
    return fmod(unixDay + 3n, 7n); // 0 = Monday; 1970-01-01 was a Thursday
  }

  // Unix day of day 0 of a week-year: the Monday of the week containing 4 January.
  function yearStartBig(weekYear) {
    var jan4 = daysFromCivil(weekYear, 1n, 4n);
    return jan4 - weekdayOfUnixDay(jan4);
  }

  function yearStart(weekYear) {
    return Number(yearStartBig(toBig(weekYear, 'week_year')));
  }

  function yearLength(weekYear) {
    var y = toBig(weekYear, 'week_year');
    return Number(yearStartBig(y + 1n) - yearStartBig(y)); // 364 or 371
  }

  function isLongYear(weekYear) {
    return yearLength(weekYear) === 371;
  }

  // Every field of an instant given as integer nanoseconds since 1970-01-01T00:00:00Z.
  function fields(unixNs) {
    var ns = toBig(unixNs, 'unix_ns');
    var unixDay = fdiv(ns, NS_PER_DAY);
    var nsOfDay = ns - unixDay * NS_PER_DAY;
    var wd = weekdayOfUnixDay(unixDay);
    var weekYear = civilYear(unixDay - wd + 3n); // the year of this week's Thursday
    var ys = yearStartBig(weekYear);
    var day = Number(unixDay - ys);
    return {
      week_year: Number(weekYear),
      day: day,
      ns_of_day: nsOfDay, // BigInt
      weekday: Number(wd),
      week: Math.floor(day / 7),
      quarter: Math.floor(day / 91),
      leap_week: day >= 364,
      long_year: yearStartBig(weekYear + 1n) - ys === 371n,
      mjd_day: Number(unixDay + MJD_UNIX_EPOCH),
      unix_day: Number(unixDay)
    };
  }

  function toUnixNs(weekYear, day, nsOfDay) {
    var y = toBig(weekYear, 'week_year');
    var d = toBig(day, 'day');
    var n = toBig(nsOfDay === undefined ? 0 : nsOfDay, 'ns_of_day');
    if (d < 0n || d >= yearStartBig(y + 1n) - yearStartBig(y)) throw new Error('EMT: day out of range for year');
    if (n < 0n || n >= NS_PER_DAY) throw new Error('EMT: time of day out of range');
    return (yearStartBig(y) + d) * NS_PER_DAY + n;
  }

  // Same day number n week-years on. A leap-week day (364-370) landing in a short year
  // clamps to day 363, or throws when strict is true.
  function plusYears(unixNs, n, strict) {
    var f = fields(unixNs);
    var y = BigInt(f.week_year) + toBig(n, 'years');
    var day = BigInt(f.day);
    if (day >= yearStartBig(y + 1n) - yearStartBig(y)) {
      if (strict) throw new Error('EMT: no such day in target year');
      day = 363n;
    }
    return (yearStartBig(y) + day) * NS_PER_DAY + f.ns_of_day;
  }

  // ---------- formatting (fractions are TRUNCATED, never rounded) ----------

  function fracDigits(nsOfDay, p) {
    return p ? pad(nsOfDay * pow10(p) / NS_PER_DAY, p) : '';
  }

  function fmtYear(y) {
    return (y < 0 ? '-' : '') + pad(Math.abs(y), 4);
  }

  function stampWith(unixNs, p, sep) {
    var f = fields(unixNs);
    var s = fmtYear(f.week_year) + sep + pad(f.day, 3);
    return p ? s + '.' + fracDigits(f.ns_of_day, p) : s;
  }

  // '2026@346.53412'. digits 0 gives the date alone, '2026@346'.
  function formatStamp(unixNs, digits) {
    return stampWith(unixNs, precision(digits, 5, 0), '@');
  }

  // '2026emt346.53412': the one fallback where '@' is not allowed.
  function formatRestricted(unixNs, digits) {
    return stampWith(unixNs, precision(digits, 5, 0), 'emt');
  }

  // '2026%40346.53412': inside a URL path or query.
  function formatUrl(unixNs, digits) {
    return stampWith(unixNs, precision(digits, 5, 0), '%40');
  }

  // '@346.534': DISPLAY ONLY (week-year implied). Never stored, never parsed.
  function formatShort(unixNs, digits) {
    var p = precision(digits, 3, 0);
    var f = fields(unixNs);
    return '@' + pad(f.day, 3) + (p ? '.' + fracDigits(f.ns_of_day, p) : '');
  }

  // '534emt' or '534.12emt': millidays, then decimals of a milliday. digits >= 3.
  function formatTime(unixNs, digits) {
    var p = precision(digits, 3, 3);
    var d = fracDigits(fmod(toBig(unixNs, 'unix_ns'), NS_PER_DAY), p);
    return d.slice(0, 3) + (p > 3 ? '.' + d.slice(3) : '') + 'emt';
  }

  // '.534': clock faces only.
  function formatClock(unixNs, digits) {
    var p = precision(digits, 3, 1);
    return '.' + fracDigits(fmod(toBig(unixNs, 'unix_ns'), NS_PER_DAY), p);
  }

  // 'mjd61384.53412': the true Modified Julian Date, truncated toward minus infinity.
  function formatMjd(unixNs, digits) {
    var p = precision(digits, 5, 0);
    var pw = pow10(p);
    var units = fdiv((toBig(unixNs, 'unix_ns') + MJD_UNIX_EPOCH * NS_PER_DAY) * pw, NS_PER_DAY);
    var sign = units < 0n ? '-' : '';
    if (units < 0n) units = -units;
    return 'mjd' + sign + String(units / pw) + (p ? '.' + pad(units % pw, p) : '');
  }

  // ---------- parsing (strict) ----------

  var STAMP = /^(-?)([0-9]{4,})(?:@|emt)([0-9]{3})(?:\.([0-9]{1,18}))?$/;
  var MJD = /^(?:mjd|MJD ?)(-?)([0-9]+)(?:\.([0-9]{1,18}))?$/;
  var TIME = /^([0-9]{3})(?:\.([0-9]{1,15}))?(?:emt| EMT)$/;
  var DURATION = /^(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|dd|cd|md|ud|\u00b5d)$/;
  var STAMP_SHAPE = /^-?[0-9]{4,}@[0-9]{3}(?:\.[0-9]{1,18})?$/;
  var UNIT_SCALE = { 'd': 1n, 'dd': 10n, 'cd': 100n, 'md': 1000n, 'ud': 1000000n, '\u00b5d': 1000000n };

  // Units of duration (SPEC 3b), integer nanoseconds.
  var DAY = NS_PER_DAY;               // d
  var DECIDAY = NS_PER_DAY / 10n;     // dd, 2 h 24 min
  var CENTIDAY = NS_PER_DAY / 100n;   // cd, 14 min 24 s
  var MILLIDAY = NS_PER_DAY / 1000n;  // md, 86.4 s
  var MICRODAY = NS_PER_DAY / 1000000n; // ud, 0.0864 s
  var UNITS = [['DAY', 'd', DAY], ['DECIDAY', 'dd', DECIDAY], ['CENTIDAY', 'cd', CENTIDAY],
    ['MILLIDAY', 'md', MILLIDAY], ['MICRODAY', 'ud', MICRODAY]];

  // The earliest whole unit inside [units/scale, (units+1)/scale) days, where a day holds
  // perDay units (nanoseconds, or milliseconds for a spreadsheet date). If the interval is
  // narrower than one unit and contains none, the floor of its start.
  function earliest(units, scale, perDay) {
    var c = -fdiv(-units * perDay, scale); // ceiling of the interval start
    return c * scale < (units + 1n) * perDay ? c : fdiv(units * perDay, scale);
  }

  function parseAt(s, perDay) {
    if (typeof s !== 'string') throw new Error('EMT: not an Earth Metric Time string');
    var m = STAMP.exec(s);
    if (m) {
      var y = m[2];
      if ((y.length > 4 && y.charAt(0) === '0') || (m[1] && /^0+$/.test(y))) {
        throw new Error('EMT: non-canonical year in "' + s + '"');
      }
      if (y.length > 9) throw new Error('EMT: week_year out of range in "' + s + '"');
      var weekYear = m[1] ? -BigInt(y) : BigInt(y);
      var day = BigInt(m[3]);
      var start = yearStartBig(weekYear);
      if (day >= yearStartBig(weekYear + 1n) - start) {
        throw new Error('EMT: day does not exist in that week-year: "' + s + '"');
      }
      var frac = m[4] ? earliest(BigInt(m[4]), pow10(m[4].length), perDay) : 0n;
      return (start + day) * perDay + frac;
    }
    m = MJD.exec(s);
    if (m) {
      var n = m[2];
      var f = m[3] || '';
      if (n.length > 1 && n.charAt(0) === '0') throw new Error('EMT: non-canonical day count in "' + s + '"');
      var units = BigInt(n + f);
      if (m[1]) {
        if (units === 0n) throw new Error('EMT: negative zero in "' + s + '"');
        units = -units;
      }
      return earliest(units, pow10(f.length), perDay) - MJD_UNIX_EPOCH * perDay;
    }
    throw new Error('EMT: not an Earth Metric Time string: "' + s + '"');
  }

  // Stamp, restricted form or day count -> integer nanoseconds (BigInt): the earliest
  // nanosecond inside the interval the string names.
  function parse(s) {
    return parseAt(s, NS_PER_DAY);
  }

  // The same rule at millisecond resolution (what a spreadsheet date-time can hold): the
  // earliest millisecond inside the interval, else the floor of its start. BigInt milliseconds.
  function parseMs(s) {
    return parseAt(s, MS_PER_DAY);
  }

  function unUrl(s) {
    return typeof s === 'string' ? s.replace('%40', '@') : s; // first occurrence only
  }

  function parseUrl(s) {
    return parse(unUrl(s));
  }

  // '534emt', '534.12emt', '534 EMT' -> nanoseconds of day (BigInt).
  function parseTime(s) {
    var m = typeof s === 'string' ? TIME.exec(s) : null;
    if (!m) throw new Error('EMT: not an Earth Metric Time time of day: "' + s + '"');
    var digits = m[1] + (m[2] || '');
    return earliest(BigInt(digits), pow10(digits.length), NS_PER_DAY);
  }

  function isStamp(s) {
    return typeof s === 'string' && STAMP_SHAPE.test(s);
  }

  function isValid(s) {
    try {
      parse(s);
      return true;
    } catch (e) {
      return false;
    }
  }

  // ---------- durations ----------

  // Decimal days ('0.062d'), decidays ('dd'), centidays ('cd'), millidays ('62.500md') or
  // microdays ('ud'). Truncated toward zero. The default output (days, 3 digits) is unchanged.
  function formatDuration(ns, unit, digits) {
    var n = toBig(ns, 'duration');
    unit = (unit === undefined || unit === null || unit === '') ? 'd' : unit;
    if (!Object.prototype.hasOwnProperty.call(UNIT_SCALE, unit)) {
      throw new Error('EMT: unknown duration unit "' + unit + '" (use d, dd, cd, md or ud)');
    }
    var p = precision(digits, 3, 0);
    var pw = pow10(p);
    var units = (n < 0n ? -n : n) * UNIT_SCALE[unit] * pw / NS_PER_DAY;
    var sign = (n < 0n && units !== 0n) ? '-' : '';
    return sign + String(units / pw) + (p ? '.' + pad(units % pw, p) : '') + (unit === '\u00b5d' ? 'ud' : unit);
  }

  // '0.0625d', '62.5md', '10ud', '-1.5d' -> signed nanoseconds (BigInt): the smallest
  // magnitude inside the written interval, else truncated toward zero; then the sign.
  function parseDuration(s) {
    var m = typeof s === 'string' ? DURATION.exec(s) : null;
    if (!m) throw new Error('EMT: not an Earth Metric Time duration: "' + s + '"');
    var f = m[3] || '';
    if (m[2].length > 1 && m[2].charAt(0) === '0') throw new Error('EMT: non-canonical duration: "' + s + '"');
    var ns = earliest(BigInt(m[2] + f), UNIT_SCALE[m[4]] * pow10(f.length), NS_PER_DAY);
    return m[1] ? -ns : ns;
  }

  // ---------- durations in words (SPEC 3b) ----------

  var DW_FORMAL = { d: ['day', 'days'], dd: ['deciday', 'decidays'], cd: ['centiday', 'centidays'],
    md: ['milliday', 'millidays'], ud: ['microday', 'microdays'] };
  var DW_SHORT = { d: ['day', 'days'], dd: ['deci', 'deci'], cd: ['centi', 'centi'],
    md: ['milli', 'milli'], ud: ['micro', 'micro'] };
  var DW_RX = /^(-?[0-9]+(?:\.[0-9]{1,18})?) ([a-z]+)$/;
  var DW_WORDS = {}; // word -> [symbol, 'one' | 'many' | 'any']
  ['d', 'dd', 'cd', 'md', 'ud'].forEach(function (sym) {
    [DW_FORMAL, DW_SHORT].forEach(function (names) {
      if (!Object.prototype.hasOwnProperty.call(DW_WORDS, names[sym][0])) DW_WORDS[names[sym][0]] = [sym, 'one'];
      DW_WORDS[names[sym][1]] = [sym, names[sym][1] !== names[sym][0] ? 'many' : 'any'];
    });
  });

  // The largest unit of which the duration holds at least one whole; microdays below that.
  function autoUnit(ns) {
    var a = ns < 0n ? -ns : ns;
    for (var i = 0; i < UNITS.length; i++) if (a >= UNITS[i][2]) return UNITS[i][1];
    return 'ud';
  }

  // '2 centi' / '2 centidays'. The number is exactly formatDuration's number (truncated toward zero,
  // digits decimals, default 0); the name is singular only when that number is exactly 1 or -1.
  // unit 'auto' (default) picks the largest unit with a whole count of at least 1.
  function durationWords(ns, unit, style, digits) {
    var n = toBig(ns, 'duration');
    unit = (unit === undefined || unit === null || unit === '') ? 'auto' : unit;
    style = (style === undefined || style === null || style === '') ? 'short' : style;
    if (style !== 'short' && style !== 'formal') throw new Error('EMT: style must be "short" or "formal"');
    if (unit === 'auto') unit = autoUnit(n);
    if (unit === '\u00b5d') unit = 'ud';
    if (!Object.prototype.hasOwnProperty.call(DW_FORMAL, unit)) {
      throw new Error('EMT: unknown duration unit "' + unit + '" (use auto, d, dd, cd, md or ud)');
    }
    var names = (style === 'short' ? DW_SHORT : DW_FORMAL)[unit];
    var text = formatDuration(n, unit, digits === undefined || digits === null || digits === '' ? 0 : digits);
    var num = text.slice(0, text.length - unit.length);
    return num + ' ' + (num.replace(/^-/, '') === '1' ? names[0] : names[1]);
  }

  // Strict inverse of durationWords: '2 centi', '1 deciday', '0.5 days' -> signed ns (BigInt), with the
  // earliest-instant rule of parseDuration. The singular name only with the number exactly 1 or -1.
  function parseDurationWords(s) {
    var m = typeof s === 'string' ? DW_RX.exec(s) : null;
    if (!m || !Object.prototype.hasOwnProperty.call(DW_WORDS, m[2])) {
      throw new Error('EMT: not an Earth Metric Time duration in words: "' + s + '"');
    }
    var w = DW_WORDS[m[2]];
    var one = m[1].replace(/^-/, '') === '1';
    if (w[1] === 'one' && !one) throw new Error('EMT: a singular unit name needs the number 1: "' + s + '"');
    if (w[1] === 'many' && one) throw new Error('EMT: a plural unit name with the number 1: "' + s + '"');
    return parseDuration(m[1] + w[0]);
  }

  // ---------- spoken English ----------

  var ONES = 'zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen'.split(' ');
  var TENS = '_ _ twenty thirty forty fifty sixty seventy eighty ninety'.split(' ');

  // 534 -> 'five thirty-four E M T'
  function spoken(millidays) {
    if (typeof millidays !== 'number' || !Number.isInteger(millidays) || millidays < 0 || millidays > 999) {
      throw new Error('EMT: millidays must be a whole number from 0 to 999');
    }
    var h = Math.floor(millidays / 100);
    var r = millidays % 100;
    var tail;
    if (r === 0) tail = 'hundred';
    else if (r < 10) tail = 'oh ' + ONES[r];
    else if (r < 20) tail = ONES[r];
    else tail = TENS[Math.floor(r / 10)] + (r % 10 ? '-' + ONES[r % 10] : '');
    return ONES[h] + ' ' + tail + ' E M T';
  }

  // ---------- weeks, quarters and dates in words (SPEC 3a, English) ----------

  var WEEKDAYS = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  var SEASONS = ['Winter', 'Spring', 'Summer', 'Fall'];
  var STYLES = ['day', 'quarter', 'season', 'year', 'week', 'display', 'moon'];

  function ordinal(n) {
    var r100 = n % 100;
    var suf = (r100 >= 10 && r100 <= 20) ? 'th' : ({ 1: 'st', 2: 'nd', 3: 'rd' }[n % 10] || 'th');
    return n + suf;
  }

  function dayNumber(day, what) {
    if (typeof day !== 'number' || !Number.isInteger(day)) throw new Error('EMT: ' + (what || 'day') + ' must be a whole number');
    return day;
  }

  // 1-based display labels of a day of a week-year. quarter_number and week_of_quarter are null
  // in the leap week, which belongs to no quarter.
  function labels(weekYear, day) {
    day = dayNumber(day);
    if (day < 0 || day >= yearLength(weekYear)) throw new Error('EMT: day out of range for year');
    var leap = day >= 364;
    return {
      iso_week: Math.floor(day / 7) + 1,
      iso_weekday: day % 7 + 1,
      quarter_number: leap ? null : Math.floor(day / 91) + 1,
      week_of_quarter: leap ? null : Math.floor((day % 91) / 7) + 1,
      weekday_name: WEEKDAYS[day % 7],
      leap_week: leap,
      // draft 7: optional four-week moons (1-13) and the day of the moon (1-28); none in the leap week
      moon: leap ? null : Math.floor(day / 28) + 1,
      day_of_moon: leap ? null : day % 28 + 1
    };
  }

  // English written-out form. style: day | quarter (default) | season | year | week | display | moon.
  function words(weekYear, day, style) {
    style = (style === undefined || style === null || style === '') ? 'quarter' : style;
    if (STYLES.indexOf(style) < 0) throw new Error('EMT: unknown style "' + style + '" (use ' + STYLES.join(', ') + ')');
    var L = labels(weekYear, day);
    var wd = L.weekday_name;
    var y = fmtYear(Number(toBig(weekYear, 'week_year')));
    if (style === 'day') return y + ' day ' + pad(day, 3);
    if (style === 'display') {
      return L.leap_week ? wd + ' \u00b7 leap week' : wd + ' \u00b7 week ' + L.iso_week + ' \u00b7 Q' + L.quarter_number;
    }
    if (L.leap_week && (style === 'quarter' || style === 'season' || style === 'moon')) return 'leap ' + wd + ' ' + y;
    if (style === 'moon') return 'moon ' + L.moon + ', day ' + L.day_of_moon + ', ' + y;
    if (style === 'quarter') return 'the ' + ordinal(L.week_of_quarter) + ' ' + wd + ' of Q' + L.quarter_number + ' ' + y;
    if (style === 'season') return 'the ' + ordinal(L.week_of_quarter) + ' ' + wd + ' of ' + SEASONS[L.quarter_number - 1] + ' ' + y;
    if (style === 'year') return 'the ' + ordinal(L.iso_week) + ' ' + wd + ' of ' + y;
    return wd + ' of week ' + L.iso_week + ', ' + y;
  }

  var W_YEAR = '(-?[0-9]{4,})';
  var W_WD = '(' + WEEKDAYS.join('|') + ')';
  var W_ORD = '([1-9][0-9]?)(st|nd|rd|th)';
  var W_PATTERNS = [
    ['day', new RegExp('^' + W_YEAR + ' day ([0-9]{3})$')],
    ['quarter', new RegExp('^the ' + W_ORD + ' ' + W_WD + ' of Q([1-4]) ' + W_YEAR + '$')],
    ['season', new RegExp('^the ' + W_ORD + ' ' + W_WD + ' of (Winter|Spring|Summer|Fall|Autumn) ' + W_YEAR + '$')],
    ['year', new RegExp('^the ' + W_ORD + ' ' + W_WD + ' of ' + W_YEAR + '$')],
    ['week', new RegExp('^' + W_WD + ' of week ([1-9][0-9]?), ' + W_YEAR + '$')],
    ['leap', new RegExp('^leap ' + W_WD + ' ' + W_YEAR + '$')],
    ['moon', new RegExp('^moon ([1-9][0-9]?), day ([1-9][0-9]?), ' + W_YEAR + '$')]
  ];

  function wordsYear(s) {
    var digits = s.charAt(0) === '-' ? s.slice(1) : s;
    if ((s.charAt(0) === '-' && /^0+$/.test(digits)) || (digits.length > 4 && digits.charAt(0) === '0')) {
      throw new Error('EMT: non-canonical year in "' + s + '"');
    }
    if (digits.length > 9) throw new Error('EMT: week_year out of range');
    return Number(s);
  }

  // Strict inverse of words(): { week_year, day }. Exact casing and spacing; the ordinal suffix
  // must be the right one for the number. "Autumn" is accepted as well as "Fall".
  function parseWords(s) {
    if (typeof s !== 'string') throw new Error('EMT: not an Earth Metric Time date in words');
    for (var i = 0; i < W_PATTERNS.length; i++) {
      var kind = W_PATTERNS[i][0];
      var m = W_PATTERNS[i][1].exec(s);
      if (!m) continue;
      var y, d;
      if (kind === 'day') {
        y = wordsYear(m[1]); d = Number(m[2]);
      } else if (kind === 'moon') {
        var mo = Number(m[1]), dm = Number(m[2]);
        if (mo > 13 || dm > 28) throw new Error('EMT: a year has 13 moons of 28 days: "' + s + '"');
        y = wordsYear(m[3]); d = (mo - 1) * 28 + dm - 1;
      } else if (kind === 'leap') {
        y = wordsYear(m[2]); d = 364 + WEEKDAYS.indexOf(m[1]);
      } else if (kind === 'week') {
        y = wordsYear(m[3]); d = (Number(m[2]) - 1) * 7 + WEEKDAYS.indexOf(m[1]);
      } else {
        var n = Number(m[1]);
        if (ordinal(n) !== n + m[2]) throw new Error('EMT: wrong ordinal suffix in "' + s + '"');
        var w = WEEKDAYS.indexOf(m[3]);
        if (kind === 'year') {
          y = wordsYear(m[4]); d = (n - 1) * 7 + w;
        } else {
          var q = kind === 'quarter' ? Number(m[4]) - 1 : (m[4] === 'Autumn' ? 3 : SEASONS.indexOf(m[4]));
          y = wordsYear(m[5]);
          if (n > 13) throw new Error('EMT: a quarter has 13 weeks: "' + s + '"');
          d = q * 91 + (n - 1) * 7 + w;
        }
      }
      if (d < 0 || d >= yearLength(y)) throw new Error('EMT: no such day in that year: "' + s + '"');
      return { week_year: y, day: d };
    }
    throw new Error('EMT: not an Earth Metric Time date in words: "' + s + '"');
  }

  // ---------- recurrences ----------

  function checkWeekday(isoWeekday) {
    if (typeof isoWeekday !== 'number' || !Number.isInteger(isoWeekday) || isoWeekday < 1 || isoWeekday > 7) {
      throw new Error('EMT: weekday must be a whole number from 1 (Monday) to 7 (Sunday)');
    }
  }

  // Day number of the nth (1..13, or -1..-13 from the end) weekday (1 = Monday) of a quarter (1..4).
  function nthWeekdayOfQuarter(weekYear, quarterNumber, n, isoWeekday) {
    toBig(weekYear, 'week_year');
    checkWeekday(isoWeekday);
    if (typeof quarterNumber !== 'number' || !Number.isInteger(quarterNumber) || quarterNumber < 1 || quarterNumber > 4) {
      throw new Error('EMT: quarter must be a whole number from 1 to 4');
    }
    if (typeof n !== 'number' || !Number.isInteger(n) || n === 0 || n < -13 || n > 13) {
      throw new Error('EMT: n must be a whole number from 1 to 13 or -1 to -13');
    }
    var week = n > 0 ? n - 1 : 13 + n;
    return (quarterNumber - 1) * 91 + week * 7 + isoWeekday - 1;
  }

  // Day number of the nth (1..52/53, or negative from the end) weekday of a week-year.
  function nthWeekdayOfYear(weekYear, n, isoWeekday) {
    var weeks = yearLength(weekYear) / 7;
    checkWeekday(isoWeekday);
    if (typeof n !== 'number' || !Number.isInteger(n) || n === 0 || n < -weeks || n > weeks) {
      throw new Error('EMT: n must be a whole number from 1 to ' + weeks + ' or -1 to -' + weeks + ' in this week-year');
    }
    var week = n > 0 ? n - 1 : weeks + n;
    return week * 7 + isoWeekday - 1;
  }

  // Start (00:00 UTC) of the next nth-weekday-of-the-quarter strictly after an instant -> unix ns (BigInt).
  function nextQuarterly(afterNs, n, isoWeekday) {
    var after = toBig(afterNs, 'unix_ns');
    var y = fields(after).week_year;
    for (var yy = y; yy <= y + 1; yy++) {
      for (var q = 1; q <= 4; q++) {
        var t = toUnixNs(yy, nthWeekdayOfQuarter(yy, q, n, isoWeekday));
        if (t > after) return t;
      }
    }
    throw new Error('EMT: unreachable');
  }

  return {
    NS_PER_DAY: NS_PER_DAY,
    MS_PER_DAY: MS_PER_DAY,
    fields: fields,
    toUnixNs: toUnixNs,
    plusYears: plusYears,
    yearStart: yearStart,
    yearLength: yearLength,
    isLongYear: isLongYear,
    formatStamp: formatStamp,
    formatRestricted: formatRestricted,
    formatUrl: formatUrl,
    formatShort: formatShort,
    formatTime: formatTime,
    formatClock: formatClock,
    formatMjd: formatMjd,
    parse: parse,
    parseMs: parseMs,
    parseUrl: parseUrl,
    parseTime: parseTime,
    isStamp: isStamp,
    isValid: isValid,
    formatDuration: formatDuration,
    parseDuration: parseDuration,
    DAY: DAY,
    DECIDAY: DECIDAY,
    CENTIDAY: CENTIDAY,
    MILLIDAY: MILLIDAY,
    MICRODAY: MICRODAY,
    UNITS: UNITS,
    durationWords: durationWords,
    parseDurationWords: parseDurationWords,
    spoken: spoken,
    WEEKDAYS: WEEKDAYS,
    ordinal: ordinal,
    labels: labels,
    words: words,
    parseWords: parseWords,
    nthWeekdayOfQuarter: nthWeekdayOfQuarter,
    nthWeekdayOfYear: nthWeekdayOfYear,
    nextQuarterly: nextQuarterly
  };
})();

// =====================================================================================
// Google Sheets glue. Functions ending in _ are private (not offered as custom functions).
// =====================================================================================

var EMT_MAX_DATE_MS_ = 8640000000000000; // the range of a JavaScript Date
var EMT_SERIAL_UNIX_EPOCH_ = 25569; // serial day number of 1970-01-01 (day 0 is 1899-12-30)

/**
 * One cell value -> integer nanoseconds since the Unix epoch (BigInt).
 *   Date    a date-time cell, as Apps Script hands it over (millisecond resolution);
 *   string  an EMT stamp, restricted form or day count, parsed strictly;
 *   number  a spreadsheet serial day number read as UTC (days since 1899-12-30), taken to
 *           the nearest millisecond, which is far coarser than the double's own error.
 */
function emtToNs_(value) {
  if (Object.prototype.toString.call(value) === '[object Date]') {
    var ms = value.getTime();
    if (isNaN(ms)) throw new Error('EMT: invalid date');
    return BigInt(ms) * 1000000n;
  }
  if (typeof value === 'string') return EMT.parse(value);
  if (typeof value === 'number' && isFinite(value)) {
    var serialMs = Math.round((value - EMT_SERIAL_UNIX_EPOCH_) * 86400000);
    if (Math.abs(serialMs) > EMT_MAX_DATE_MS_) throw new Error('EMT: serial day number out of range');
    return BigInt(serialMs) * 1000000n;
  }
  throw new Error('EMT: expected a date-time cell, a serial day number or an EMT stamp');
}

/** Applies fn to one value or to every cell of a range; blank cells stay blank. */
function emtMap_(value, fn) {
  function one(v) {
    return (v === '' || v === null || v === undefined) ? '' : fn(v);
  }
  if (Array.isArray(value)) {
    return value.map(function (row) {
      return Array.isArray(row) ? row.map(one) : one(row);
    });
  }
  return one(value);
}

/** The optional digits argument must be a single whole number, not a range. */
function emtDigits_(digits) {
  if (Array.isArray(digits)) throw new Error('EMT: digits must be a single number, not a range');
  return (digits === undefined || digits === null || digits === '') ? undefined : digits;
}

function emtMsToDate_(ms) {
  if (ms > BigInt(EMT_MAX_DATE_MS_) || ms < -BigInt(EMT_MAX_DATE_MS_)) throw new Error('EMT: outside the range of a spreadsheet date');
  return new Date(Number(ms));
}

/**
 * The Earth Metric Time stamp of a date-time, e.g. 2026@346.53412.
 *
 * @param {Date|string|number} datetime A date-time cell or range (read as an instant; set the spreadsheet time zone to UTC), a serial number, or a stamp.
 * @param {number} digits [OPTIONAL] Fraction digits, 0 to 18. Default 5. 0 gives the date alone. Fractions are truncated, never rounded.
 * @return The stamp as text.
 * @customfunction
 */
function EMT_STAMP(datetime, digits) {
  var p = emtDigits_(digits);
  return emtMap_(datetime, function (v) { return EMT.formatStamp(emtToNs_(v), p); });
}

/**
 * The Earth Metric Time date of a date-time, e.g. 2026@346 (week-year, day number from 0).
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @return The date as text.
 * @customfunction
 */
function EMT_DATE(datetime) {
  return emtMap_(datetime, function (v) { return EMT.formatStamp(emtToNs_(v), 0); });
}

/**
 * The time of day alone, e.g. 534emt or 534.12emt: millidays of the UTC day elapsed.
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @param {number} digits [OPTIONAL] Digits, 3 to 18. Default 3.
 * @return The time as text.
 * @customfunction
 */
function EMT_TIME(datetime, digits) {
  var p = emtDigits_(digits);
  return emtMap_(datetime, function (v) { return EMT.formatTime(emtToNs_(v), p); });
}

/**
 * The clock-face form, e.g. .534 (displays only; never store or exchange it).
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @param {number} digits [OPTIONAL] Digits, 1 to 18. Default 3.
 * @return The clock reading as text.
 * @customfunction
 */
function EMT_CLOCK(datetime, digits) {
  var p = emtDigits_(digits);
  return emtMap_(datetime, function (v) { return EMT.formatClock(emtToNs_(v), p); });
}

/**
 * The short stamp without the year, e.g. @346.534. Display only: it cannot be parsed back.
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @param {number} digits [OPTIONAL] Fraction digits, 0 to 18. Default 3.
 * @return The short stamp as text.
 * @customfunction
 */
function EMT_SHORT(datetime, digits) {
  var p = emtDigits_(digits);
  return emtMap_(datetime, function (v) { return EMT.formatShort(emtToNs_(v), p); });
}

/**
 * The Modified Julian Date, e.g. mjd61384.53412.
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @param {number} digits [OPTIONAL] Fraction digits, 0 to 18. Default 5.
 * @return The day count as text.
 * @customfunction
 */
function EMT_MJD(datetime, digits) {
  var p = emtDigits_(digits);
  return emtMap_(datetime, function (v) { return EMT.formatMjd(emtToNs_(v), p); });
}

/**
 * The restricted form, e.g. 2026emt346.534: the only fallback where @ is not allowed.
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @param {number} digits [OPTIONAL] Fraction digits, 0 to 18. Default 5.
 * @return The restricted stamp as text.
 * @customfunction
 */
function EMT_RESTRICTED(datetime, digits) {
  var p = emtDigits_(digits);
  return emtMap_(datetime, function (v) { return EMT.formatRestricted(emtToNs_(v), p); });
}

/**
 * The URL form, e.g. 2026%40346.534, for use inside a URL path or query.
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @param {number} digits [OPTIONAL] Fraction digits, 0 to 18. Default 5.
 * @return The URL-safe stamp as text.
 * @customfunction
 */
function EMT_URL(datetime, digits) {
  var p = emtDigits_(digits);
  return emtMap_(datetime, function (v) { return EMT.formatUrl(emtToNs_(v), p); });
}

/**
 * The week-year: the ISO 8601 week-numbering year, NOT the calendar year (1 January 2027 is in week-year 2026).
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @return The week-year as a number.
 * @customfunction
 */
function EMT_WEEK_YEAR(datetime) {
  return emtMap_(datetime, function (v) { return EMT.fields(emtToNs_(v)).week_year; });
}

/**
 * The day number within the week-year, counted from 0 (0 to 363, or 370 in a long year).
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @return The day number.
 * @customfunction
 */
function EMT_DAY(datetime) {
  return emtMap_(datetime, function (v) { return EMT.fields(emtToNs_(v)).day; });
}

/**
 * The weekday, counted from 0: 0 = Monday ... 6 = Sunday (UTC).
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @return The weekday number.
 * @customfunction
 */
function EMT_WEEKDAY(datetime) {
  return emtMap_(datetime, function (v) { return EMT.fields(emtToNs_(v)).weekday; });
}

/**
 * The week of the week-year, counted from 0 (the ISO week number minus one).
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @return The week number.
 * @customfunction
 */
function EMT_WEEK(datetime) {
  return emtMap_(datetime, function (v) { return EMT.fields(emtToNs_(v)).week; });
}

/**
 * The quarter, counted from 0 (0 to 3); 4 means the leap week, which belongs to no quarter.
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @return The quarter number.
 * @customfunction
 */
function EMT_QUARTER(datetime) {
  return emtMap_(datetime, function (v) { return EMT.fields(emtToNs_(v)).quarter; });
}

/**
 * TRUE when the instant falls in the leap week (days 364 to 370 of a long week-year).
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @return TRUE or FALSE.
 * @customfunction
 */
function EMT_LEAP_WEEK(datetime) {
  return emtMap_(datetime, function (v) { return EMT.fields(emtToNs_(v)).leap_week; });
}

/**
 * TRUE when the instant's week-year is a long one (371 days).
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @return TRUE or FALSE.
 * @customfunction
 */
function EMT_LONG_YEAR(datetime) {
  return emtMap_(datetime, function (v) { return EMT.fields(emtToNs_(v)).long_year; });
}

/**
 * The whole Modified Julian Day number of the instant.
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @return The MJD day as a number.
 * @customfunction
 */
function EMT_MJD_DAY(datetime) {
  return emtMap_(datetime, function (v) { return EMT.fields(emtToNs_(v)).mjd_day; });
}

/**
 * Milliseconds since 1970-01-01T00:00:00Z of a date-time or of a stamp.
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp (a stamp gives the earliest millisecond it names).
 * @return Unix milliseconds as a number.
 * @customfunction
 */
function EMT_UNIX_MS(datetime) {
  return emtMap_(datetime, function (v) {
    if (typeof v === 'string') return Number(EMT.parseMs(v));
    return Number(emtToNs_(v) / 1000000n);
  });
}

/**
 * Parses a stamp (2026@346.534), restricted form (2026emt346.534), URL form or day count (mjd61384.534) into a date-time.
 * Strict: anything else is an error. The result is the earliest millisecond inside the interval the text names.
 * Format the cell as a date-time; it shows in the spreadsheet's time zone.
 *
 * @param {string} text The text to parse, or a range of texts.
 * @return A date-time.
 * @customfunction
 */
function EMT_PARSE(text) {
  return emtMap_(text, function (v) {
    if (typeof v !== 'string') throw new Error('EMT: EMT_PARSE needs text (format the cell as plain text)');
    return emtMsToDate_(EMT.parseMs(v.replace('%40', '@')));
  });
}

/**
 * Parses a time alone (534emt, 534.12emt, 534 EMT) into the fraction of a day, which a cell can show as a time or a number.
 *
 * @param {string} text The text to parse, or a range of texts.
 * @param {string} as [OPTIONAL] "days" (default) for a fraction of a day as a number, "ns" for exact nanoseconds of day as text.
 * @return The time of day.
 * @customfunction
 */
function EMT_PARSE_TIME(text, as) {
  var mode = emtMode_(as);
  return emtMap_(text, function (v) {
    var ns = EMT.parseTime(v);
    return mode === 'ns' ? String(ns) : Number(ns) / 86400e9;
  });
}

/**
 * TRUE when the text is a valid stamp, restricted form or day count.
 *
 * @param {string} text The text to test, or a range.
 * @return TRUE or FALSE.
 * @customfunction
 */
function EMT_IS_VALID(text) {
  return emtMap_(text, function (v) { return EMT.isValid(v); });
}

/**
 * TRUE when the text has the shape of a stamp such as 2026@346.534. Use it to keep stamps away from e-mail handling.
 *
 * @param {string} text The text to test, or a range.
 * @return TRUE or FALSE.
 * @customfunction
 */
function EMT_IS_STAMP(text) {
  return emtMap_(text, function (v) { return EMT.isStamp(v); });
}

function emtMode_(as) {
  if (as === undefined || as === null || as === '') return 'days';
  if (as === 'days' || as === 'ns') return as;
  throw new Error('EMT: the second argument must be "days" or "ns"');
}

/**
 * Writes a duration given in days as decimal days (0.062d), decidays (0.625dd), centidays (6.25cd), millidays (62.5md) or microdays (62500ud). Truncated toward zero.
 *
 * @param {number} days The duration in days as a number (for a duration-formatted cell use N(A2)), or a range.
 * @param {string} unit [OPTIONAL] "d" (default), "dd", "cd", "md" or "ud".
 * @param {number} digits [OPTIONAL] Fraction digits, 0 to 18. Default 3.
 * @return The duration as text.
 * @customfunction
 */
function EMT_DURATION(days, unit, digits) {
  var p = emtDigits_(digits);
  if (Array.isArray(unit)) throw new Error('EMT: unit must be a single value, not a range');
  return emtMap_(days, function (v) {
    if (typeof v !== 'number' || !isFinite(v)) {
      throw new Error('EMT: EMT_DURATION needs a number of days (for a duration cell use N(cell))');
    }
    var ms = Math.round(v * 86400000); // a spreadsheet duration is taken to the nearest millisecond
    if (!Number.isSafeInteger(ms)) throw new Error('EMT: duration out of range');
    return EMT.formatDuration(BigInt(ms) * 1000000n, unit, p);
  });
}

/**
 * Parses a written duration (0.0625d, 2cd, 62.5md, 10ud, -1.5d) into days. Strict.
 *
 * @param {string} text The text to parse, or a range of texts.
 * @param {string} as [OPTIONAL] "days" (default) for a number of days, "ns" for exact signed nanoseconds as text.
 * @return The duration.
 * @customfunction
 */
function EMT_PARSE_DURATION(text, as) {
  var mode = emtMode_(as);
  return emtMap_(text, function (v) {
    var ns = EMT.parseDuration(v);
    return mode === 'ns' ? String(ns) : Number(ns) / 86400e9;
  });
}

/**
 * The spoken English form of a time, e.g. "five thirty-four E M T".
 *
 * @param {Date|string|number} value A date-time cell or range or a stamp; or a whole number of millidays from 0 to 999.
 * @return The words as text.
 * @customfunction
 */
function EMT_SPOKEN(value) {
  return emtMap_(value, function (v) {
    if (typeof v === 'number') return EMT.spoken(v);
    return EMT.spoken(Number(EMT.fields(emtToNs_(v)).ns_of_day / 86400000000n));
  });
}

/** The 1-based labels (SPEC 3a) of the day an instant falls on. */
function emtLabels_(v) {
  var f = EMT.fields(emtToNs_(v));
  return EMT.labels(f.week_year, f.day);
}

/** A single whole-number argument (not a range). */
function emtScalar_(v, what) {
  if (Array.isArray(v)) throw new Error('EMT: ' + what + ' must be a single value, not a range');
  return v;
}

/**
 * The ISO week number, counted from 1 (1 to 53): the week as people say it ("week 50"). EMT_WEEK is the same minus one, for arithmetic.
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @return The week number, 1 to 53.
 * @customfunction
 */
function EMT_ISO_WEEK(datetime) {
  return emtMap_(datetime, function (v) { return emtLabels_(v).iso_week; });
}

/**
 * The weekday counted from 1: 1 = Monday ... 7 = Sunday (UTC). EMT_WEEKDAY is the same minus one.
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @return The weekday number, 1 to 7.
 * @customfunction
 */
function EMT_ISO_WEEKDAY(datetime) {
  return emtMap_(datetime, function (v) { return emtLabels_(v).iso_weekday; });
}

/**
 * The quarter counted from 1 (1 to 4), as in "Q4". Empty in the leap week, which belongs to no quarter.
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @return The quarter number, 1 to 4, or empty.
 * @customfunction
 */
function EMT_QUARTER_NUMBER(datetime) {
  return emtMap_(datetime, function (v) {
    var q = emtLabels_(v).quarter_number;
    return q === null ? '' : q;
  });
}

/**
 * The week of the quarter counted from 1 (1 to 13). Empty in the leap week.
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @return The week of the quarter, 1 to 13, or empty.
 * @customfunction
 */
function EMT_WEEK_OF_QUARTER(datetime) {
  return emtMap_(datetime, function (v) {
    var w = emtLabels_(v).week_of_quarter;
    return w === null ? '' : w;
  });
}

/**
 * The weekday name in English (UTC), e.g. Thursday.
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @return The weekday name.
 * @customfunction
 */
function EMT_WEEKDAY_NAME(datetime) {
  return emtMap_(datetime, function (v) { return emtLabels_(v).weekday_name; });
}

/**
 * The date in words, e.g. "the 11th Thursday of Q4 2026".
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @param {string} style [OPTIONAL] "quarter" (default), "season" (the 11th Thursday of Fall 2026), "year" (the 50th Thursday of 2026), "week" (Thursday of week 50, 2026), "day" (2026 day 346), "moon" (moon 13, day 11, 2026) or "display" (Thursday, week 50, Q4).
 * @return The words as text.
 * @customfunction
 */
function EMT_WORDS(datetime, style) {
  emtScalar_(style, 'style');
  return emtMap_(datetime, function (v) {
    var f = EMT.fields(emtToNs_(v));
    return EMT.words(f.week_year, f.day, style);
  });
}

/**
 * Reads a date written in words (any form EMT_WORDS writes, "Autumn" as well as "Fall") into a date at 00:00 UTC. Strict: exact casing, spacing and ordinal suffix.
 *
 * @param {string} text The text to read, or a range of texts.
 * @return A date-time.
 * @customfunction
 */
function EMT_PARSE_WORDS(text) {
  return emtMap_(text, function (v) {
    var r = EMT.parseWords(v);
    return emtMsToDate_(EMT.toUnixNs(r.week_year, r.day) / 1000000n);
  });
}

/**
 * The date (00:00 UTC) of the nth given weekday of a quarter, e.g. the 3rd Monday of Q1 2026.
 *
 * @param {number} week_year The week-year.
 * @param {number} quarter The quarter, 1 to 4.
 * @param {number} n Which one: 1 to 13, or -1 (the last) to -13 counting from the end.
 * @param {number} weekday The weekday: 1 = Monday ... 7 = Sunday.
 * @return A date-time.
 * @customfunction
 */
function EMT_NTH_WEEKDAY_OF_QUARTER(week_year, quarter, n, weekday) {
  var y = emtScalar_(week_year, 'week_year');
  var day = EMT.nthWeekdayOfQuarter(y, emtScalar_(quarter, 'quarter'), emtScalar_(n, 'n'), emtScalar_(weekday, 'weekday'));
  return emtMsToDate_(EMT.toUnixNs(y, day) / 1000000n);
}

/**
 * The date (00:00 UTC) of the nth given weekday of a week-year, e.g. the 50th Thursday of 2026.
 *
 * @param {number} week_year The week-year.
 * @param {number} n Which one: 1 to 52 (53 in a long year), or negative counting from the end.
 * @param {number} weekday The weekday: 1 = Monday ... 7 = Sunday.
 * @return A date-time.
 * @customfunction
 */
function EMT_NTH_WEEKDAY_OF_YEAR(week_year, n, weekday) {
  var y = emtScalar_(week_year, 'week_year');
  var day = EMT.nthWeekdayOfYear(y, emtScalar_(n, 'n'), emtScalar_(weekday, 'weekday'));
  return emtMsToDate_(EMT.toUnixNs(y, day) / 1000000n);
}

/**
 * The date (00:00 UTC) of the next nth given weekday of a quarter strictly after an instant, e.g. the next "third Monday of the quarter".
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @param {number} n Which one: 1 to 13, or -1 (the last) to -13 counting from the end.
 * @param {number} weekday The weekday: 1 = Monday ... 7 = Sunday.
 * @return A date-time.
 * @customfunction
 */
function EMT_NEXT_QUARTERLY(datetime, n, weekday) {
  var nn = emtScalar_(n, 'n');
  var wd = emtScalar_(weekday, 'weekday');
  return emtMap_(datetime, function (v) {
    return emtMsToDate_(EMT.nextQuarterly(emtToNs_(v), nn, wd) / 1000000n);
  });
}

/**
 * The moon, 1 to 13: an optional four-week label (moon = day / 28 + 1). Empty in the leap week, which belongs to no moon.
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @return The moon, 1 to 13, or empty.
 * @customfunction
 */
function EMT_MOON(datetime) {
  return emtMap_(datetime, function (v) {
    var m = emtLabels_(v).moon;
    return m === null ? '' : m;
  });
}

/**
 * The day of the moon, 1 to 28 (every moon begins on a Monday). Empty in the leap week.
 *
 * @param {Date|string|number} datetime A date-time cell or range, a serial number, or a stamp.
 * @return The day of the moon, 1 to 28, or empty.
 * @customfunction
 */
function EMT_DAY_OF_MOON(datetime) {
  return emtMap_(datetime, function (v) {
    var d = emtLabels_(v).day_of_moon;
    return d === null ? '' : d;
  });
}

/**
 * Writes a duration given in days in words, e.g. "2 centi" (short, the everyday form) or "2 centidays" (formal). Truncated toward zero.
 *
 * @param {number} days The duration in days as a number (for a duration-formatted cell use N(A2)), or a range.
 * @param {string} unit [OPTIONAL] "auto" (default: the largest unit holding one whole), "d", "dd", "cd", "md" or "ud".
 * @param {string} style [OPTIONAL] "short" (default; deci, centi, milli, micro, no plural) or "formal" (decidays, centidays, ...).
 * @param {number} digits [OPTIONAL] Decimals, 0 to 18. Default 0.
 * @return The duration in words.
 * @customfunction
 */
function EMT_DURATION_WORDS(days, unit, style, digits) {
  var p = emtDigits_(digits);
  emtScalar_(unit, 'unit');
  emtScalar_(style, 'style');
  return emtMap_(days, function (v) {
    if (typeof v !== 'number' || !isFinite(v)) {
      throw new Error('EMT: EMT_DURATION_WORDS needs a number of days (for a duration cell use N(cell))');
    }
    var ms = Math.round(v * 86400000); // a spreadsheet duration is taken to the nearest millisecond
    if (!Number.isSafeInteger(ms)) throw new Error('EMT: duration out of range');
    return EMT.durationWords(BigInt(ms) * 1000000n, unit, style, p);
  });
}

/**
 * Reads a duration written in words ("2 centi", "1 deciday", "0.5 days") into days. Strict: lower case, one space, singular only with 1.
 *
 * @param {string} text The text to read, or a range of texts.
 * @param {string} as [OPTIONAL] "days" (default) for a number of days, "ns" for exact signed nanoseconds as text.
 * @return The duration.
 * @customfunction
 */
function EMT_PARSE_DURATION_WORDS(text, as) {
  var mode = emtMode_(as);
  return emtMap_(text, function (v) {
    var ns = EMT.parseDurationWords(v);
    return mode === 'ns' ? String(ns) : Number(ns) / 86400e9;
  });
}

/**
 * The size of a unit of duration: "d" (day), "dd" (deciday), "cd" (centiday), "md" (milliday) or "ud" (microday).
 *
 * @param {string} symbol The unit symbol, or a range of them.
 * @param {string} as [OPTIONAL] "days" (default) for the size as a number of days (0.01 for cd), "ns" for exact nanoseconds as text.
 * @return The size of the unit.
 * @customfunction
 */
function EMT_UNIT(symbol, as) {
  var mode = emtMode_(as);
  return emtMap_(symbol, function (v) {
    var sym = v === '\u00b5d' ? 'ud' : v;
    for (var i = 0; i < EMT.UNITS.length; i++) {
      if (EMT.UNITS[i][1] === sym) return mode === 'ns' ? String(EMT.UNITS[i][2]) : Number(EMT.UNITS[i][2]) / 86400e9;
    }
    throw new Error('EMT: unknown unit "' + v + '" (use d, dd, cd, md or ud)');
  });
}

/**
 * The stamp of the current instant. Sheets recalculates custom functions only when an argument changes or on its own schedule.
 *
 * @param {number} digits [OPTIONAL] Fraction digits, 0 to 18. Default 5.
 * @return The current stamp as text.
 * @customfunction
 */
function EMT_NOW(digits) {
  return EMT.formatStamp(BigInt(new Date().getTime()) * 1000000n, emtDigits_(digits));
}

// Loadable by Node unchanged, so that the tests run exactly this file.
if (typeof module !== 'undefined' && module.exports) {
  module.exports = {
    EMT: EMT,
    EMT_STAMP: EMT_STAMP, EMT_DATE: EMT_DATE, EMT_TIME: EMT_TIME, EMT_CLOCK: EMT_CLOCK, EMT_SHORT: EMT_SHORT,
    EMT_MJD: EMT_MJD, EMT_RESTRICTED: EMT_RESTRICTED, EMT_URL: EMT_URL,
    EMT_WEEK_YEAR: EMT_WEEK_YEAR, EMT_DAY: EMT_DAY, EMT_WEEKDAY: EMT_WEEKDAY, EMT_WEEK: EMT_WEEK,
    EMT_QUARTER: EMT_QUARTER, EMT_LEAP_WEEK: EMT_LEAP_WEEK, EMT_LONG_YEAR: EMT_LONG_YEAR, EMT_MJD_DAY: EMT_MJD_DAY,
    EMT_UNIX_MS: EMT_UNIX_MS, EMT_PARSE: EMT_PARSE, EMT_PARSE_TIME: EMT_PARSE_TIME,
    EMT_IS_VALID: EMT_IS_VALID, EMT_IS_STAMP: EMT_IS_STAMP,
    EMT_DURATION: EMT_DURATION, EMT_PARSE_DURATION: EMT_PARSE_DURATION, EMT_SPOKEN: EMT_SPOKEN, EMT_NOW: EMT_NOW,
    EMT_ISO_WEEK: EMT_ISO_WEEK, EMT_ISO_WEEKDAY: EMT_ISO_WEEKDAY, EMT_QUARTER_NUMBER: EMT_QUARTER_NUMBER,
    EMT_WEEK_OF_QUARTER: EMT_WEEK_OF_QUARTER, EMT_WEEKDAY_NAME: EMT_WEEKDAY_NAME, EMT_WORDS: EMT_WORDS,
    EMT_PARSE_WORDS: EMT_PARSE_WORDS, EMT_NTH_WEEKDAY_OF_QUARTER: EMT_NTH_WEEKDAY_OF_QUARTER,
    EMT_NTH_WEEKDAY_OF_YEAR: EMT_NTH_WEEKDAY_OF_YEAR, EMT_NEXT_QUARTERLY: EMT_NEXT_QUARTERLY,
    EMT_MOON: EMT_MOON, EMT_DAY_OF_MOON: EMT_DAY_OF_MOON, EMT_DURATION_WORDS: EMT_DURATION_WORDS,
    EMT_PARSE_DURATION_WORDS: EMT_PARSE_DURATION_WORDS, EMT_UNIT: EMT_UNIT
  };
}
