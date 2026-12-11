import 'dart:convert';

import 'package:earthmetrictime/earthmetrictime.dart';
import 'package:test/test.dart';

import 'vectors_loader.dart';

BigInt big(Object? s) => BigInt.parse(s as String);

List<Map<String, dynamic>> rows(
    Map<String, dynamic> v, String key, int expected) {
  final list = (v[key] as List<dynamic>).cast<Map<String, dynamic>>();
  expect(list.length, expected, reason: 'number of $key cases');
  return list;
}

List<String> strings(Map<String, dynamic> v, String key, int expected) {
  final list = (v[key] as List<dynamic>).cast<String>();
  expect(list.length, expected, reason: 'number of $key cases');
  return list;
}

/// A small deterministic generator (the same sequence on the VM and in JavaScript).
class Rng {
  int _s;
  Rng(this._s);
  int below(int n) {
    _s = (_s * 1103515245 + 12345) % 2147483648; // stays below 2^53
    final hi = _s;
    _s = (_s * 1103515245 + 12345) % 2147483648;
    return ((BigInt.from(hi) << 31 | BigInt.from(_s)) % BigInt.from(n)).toInt();
  }
}

void main() {
  final v = loadVectors();
  final day = BigInt.from(emtNanosPerDay);

  test('vectors are draft 7 ($platformName)', () {
    expect(v['spec_version'], '1.0-draft7');
    expect(
        v.keys,
        containsAll([
          'instants',
          'roundtrip',
          'duration_ok',
          'duration_bad',
          'spoken',
          'words',
          'words_bad',
          'recur_quarter',
          'recur_year',
          'next_quarterly',
          'units',
          'duration_units',
          'duration_words',
          'duration_words_ok',
          'duration_words_bad',
          'moons',
          'moons_bad'
        ]));
  });

  test('instants: every row, field for field', () {
    var viaDateTime = 0;
    for (final r in rows(v, 'instants', 6576)) {
      final ns = big(r['unix_ns']);
      final t = EmtInstant.fromUnixNanoseconds(ns);
      final why = 'unix_ns ${r['unix_ns']}';
      expect(t.unixNanoseconds, ns, reason: why);
      expect(t.weekYear, r['week_year'], reason: why);
      expect(t.day, r['day'], reason: why);
      expect(BigInt.from(t.nsOfDay), big(r['ns_of_day']), reason: why);
      expect(t.weekday, r['weekday'], reason: why);
      expect(t.week, r['week'], reason: why);
      expect(t.quarter, r['quarter'], reason: why);
      // The 1-based display labels derive from the 0-based fields (SPEC 3a).
      expect(t.isoWeek, (r['week'] as int) + 1, reason: why);
      expect(t.isoWeekday, (r['weekday'] as int) + 1, reason: why);
      expect(t.quarterNumber,
          r['leap_week'] as bool ? null : (r['quarter'] as int) + 1,
          reason: why);
      expect(t.leapWeek, r['leap_week'], reason: why);
      expect(t.longYear, r['long_year'], reason: why);
      expect(t.mjdDay, r['mjd_day'], reason: why);
      expect(t.date(), r['date'], reason: why);
      expect(t.stamp(0), r['date'], reason: why);
      expect(t.stamp(3), r['stamp3'], reason: why);
      expect(t.stamp(), r['stamp5'], reason: why);
      expect(t.toString(), r['stamp5'], reason: why);
      expect(t.stamp(9), r['stamp9'], reason: why);
      expect(t.restricted(3), r['restricted3'], reason: why);
      expect(t.url(3), r['url3'], reason: why);
      expect(t.short(), r['short3'], reason: why);
      expect(t.time(), r['time3'], reason: why);
      expect(t.time(5), r['time5'], reason: why);
      expect(t.clock(), r['clock3'], reason: why);
      expect(t.clock(5), r['clock5'], reason: why);
      expect(t.mjd(0), r['mjd0'], reason: why);
      expect(t.mjd(3), r['mjd3'], reason: why);
      expect(t.mjd(), r['mjd5'], reason: why);

      // Every parseable form names an interval that contains the instant.
      for (final e in {
        'date': 0, 'stamp3': 3, 'stamp5': 5, 'stamp9': 9, 'restricted3': 3,
        'mjd0': 0, 'mjd3': 3, 'mjd5': 5 //
      }.entries) {
        final diff = ns - EmtInstant.parse(r[e.key] as String).unixNanoseconds;
        expect(diff >= BigInt.zero && diff * BigInt.from(10).pow(e.value) < day,
            isTrue,
            reason: '${r[e.key]}');
      }
      expect(EmtInstant.tryParse(r['url3'] as String), isNull);
      expect(EmtInstant.parseUrl(r['url3'] as String),
          EmtInstant.parse(r['stamp3'] as String));
      expect(emtParseTime(r['time5'] as String) <= t.nsOfDay, isTrue);

      // DateTime: exact to its resolution, and its own calendar agrees on the weekday.
      final dt = t.toDateTime();
      expect(dt.isUtc, isTrue);
      expect(dt.weekday - 1, t.weekday, reason: why);
      final back = EmtInstant.fromDateTime(dt);
      final lost = t.difference(back);
      expect(back.unixDay, t.unixDay, reason: why);
      expect(lost >= BigInt.zero && lost < BigInt.from(1000000), isTrue,
          reason: why);
      expect(EmtInstant.fromDateTime(back.toDateTime()), back, reason: why);
      // The Thursday of the instant's week is in Gregorian year weekYear (ISO 8601).
      expect(dt.add(Duration(days: 3 - t.weekday)).year, t.weekYear,
          reason: why);
      viaDateTime++;
    }
    printOnFailure('DateTime checked for $viaDateTime rows');
  });

  test('parse_ok, parse_bad, parse_url_ok, time_ok, time_bad', () {
    for (final c in rows(v, 'parse_ok', 29)) {
      expect(EmtInstant.parse(c['input'] as String).unixNanoseconds,
          big(c['unix_ns']),
          reason: '${c['input']}');
    }
    for (final s in strings(v, 'parse_bad', 41)) {
      expect(() => EmtInstant.parse(s), throwsA(isA<EmtFormatException>()),
          reason: jsonEncode(s));
      expect(EmtInstant.tryParse(s), isNull);
    }
    for (final c in rows(v, 'parse_url_ok', 3)) {
      expect(EmtInstant.parseUrl(c['input'] as String).unixNanoseconds,
          big(c['unix_ns']));
    }
    for (final c in rows(v, 'time_ok', 9)) {
      expect(
          BigInt.from(emtParseTime(c['input'] as String)), big(c['ns_of_day']),
          reason: '${c['input']}');
    }
    for (final s in strings(v, 'time_bad', 17)) {
      expect(() => emtParseTime(s), throwsA(isA<EmtFormatException>()),
          reason: jsonEncode(s));
    }
  });

  test('years and plus_years', () {
    for (final c in rows(v, 'years', 863)) {
      final y = c['week_year'] as int, length = c['length'] as int;
      expect(emtYearStart(y), c['start_unix_day']);
      expect(emtYearLength(y), length);
      expect(emtIsLongYear(y), length == 371);
      final first = EmtInstant.fromWeekYearDay(y, 0);
      expect([first.unixDay, first.weekday], [c['start_unix_day'], 0]);
      final last =
          EmtInstant.fromWeekYearDay(y, length - 1, emtNanosPerDay - 1);
      expect([last.weekYear, last.day, last.weekday], [y, length - 1, 6]);
      expect(() => EmtInstant.fromWeekYearDay(y, length), throwsRangeError);
    }
    for (final c in rows(v, 'plus_years', 9)) {
      final y = c['week_year'] as int,
          d = c['day'] as int,
          n = c['years'] as int;
      final r = emtPlusYears(y, d, n);
      expect([r.weekYear, r.day, r.clamped],
          [c['result_week_year'], c['result_day'], c['clamped']]);
      if (c['clamped'] as bool) {
        expect(() => emtPlusYears(y, d, n, clamp: false),
            throwsA(isA<EmtRangeException>()));
      } else {
        expect(emtPlusYears(y, d, n, clamp: false).day, c['result_day']);
      }
      final to = EmtInstant.fromWeekYearDay(y, d, 46137600000000).plusYears(n);
      expect([to.weekYear, to.day, to.nsOfDay],
          [c['result_week_year'], c['result_day'], 46137600000000]);
    }
  });

  test('durations, duration_ok, duration_bad', () {
    for (final c in rows(v, 'durations', 9)) {
      final ns = big(c['ns']);
      expect(emtFormatDuration(ns), c['d3']);
      expect(emtFormatDuration(ns, precision: 6), c['d6']);
      expect(
          emtFormatDuration(ns, unit: EmtDurationUnit.millidays, precision: 1),
          c['md1']);
      expect(
          emtFormatDuration(ns, unit: EmtDurationUnit.millidays, precision: 0),
          c['md0']);
      expect(
          emtFormatDuration(ns, unit: EmtDurationUnit.microdays, precision: 0),
          c['ud0']);
    }
    for (final c in rows(v, 'duration_ok', 27)) {
      expect(emtParseDuration(c['input'] as String), big(c['ns']),
          reason: '${c['input']}');
    }
    for (final s in strings(v, 'duration_bad', 26)) {
      expect(() => emtParseDuration(s), throwsA(isA<EmtFormatException>()),
          reason: jsonEncode(s));
    }
    expect(
        emtFormatDuration(emtDurationToNanoseconds(const Duration(minutes: 90)),
            precision: 4),
        '0.0625d');
  });

  test('duration_roundtrip: the smallest magnitude in the named interval', () {
    for (final c in rows(v, 'duration_roundtrip', 200)) {
      final ns = big(c['ns']);
      for (final (key, unit, p) in [
        ('d18', EmtDurationUnit.days, 18),
        ('d14', EmtDurationUnit.days, 14),
        ('md15', EmtDurationUnit.millidays, 15),
        ('ud12', EmtDurationUnit.microdays, 12),
        ('d6', EmtDurationUnit.days, 6),
      ]) {
        final text = c[key] as String, want = big(c['parsed_$key']);
        expect(emtFormatDuration(ns, unit: unit, precision: p), text);
        expect(emtParseDuration(text), want, reason: text);
        final again = emtFormatDuration(want, unit: unit, precision: p);
        expect(again == text || '-$again' == text, isTrue, reason: text);
        if (key != 'd6') expect(want, ns, reason: text);
      }
    }
  });

  test('roundtrip: the earliest nanosecond in the named interval', () {
    for (final c in rows(v, 'roundtrip', 407)) {
      final t = EmtInstant.fromUnixNanoseconds(big(c['unix_ns']));
      for (final p in [12, 14, 18]) {
        final want = EmtInstant.fromUnixNanoseconds(big(c['parsed$p']));
        final stamp = c['stamp$p'] as String, mjd = c['mjd$p'] as String;
        expect(t.stamp(p), stamp);
        expect(t.mjd(p), mjd);
        expect(EmtInstant.parse(stamp), want, reason: stamp);
        expect(EmtInstant.parse(mjd), want, reason: mjd);
        expect(want.stamp(p), stamp);
        expect(want.mjd(p), mjd);
        if (p >= 14) expect(want, t);
      }
      expect(t.time(18), c['time18']);
      expect(emtParseTime(c['time18'] as String), t.nsOfDay);
      expect(EmtInstant.parse(jsonDecode(jsonEncode(t)) as String), t);
    }
  });

  test('words: every row, every style, labels and strict reading back', () {
    const styles = {
      'day': EmtWordsStyle.day,
      'quarter': EmtWordsStyle.quarter,
      'season': EmtWordsStyle.season,
      'year': EmtWordsStyle.year,
      'week': EmtWordsStyle.week,
      'display': EmtWordsStyle.display,
    };
    for (final r in rows(v, 'words', 377)) {
      final y = r['week_year'] as int, dayText = r['day'] as String;
      final d = int.parse(dayText.substring(dayText.length - 3));
      final why = dayText;
      final l = emtLabels(y, d);
      expect(l.isoWeek, r['iso_week'], reason: why);
      expect(l.isoWeekday, r['iso_weekday'], reason: why);
      expect(l.quarterNumber, r['quarter_number'], reason: why);
      expect(l.weekOfQuarter, r['week_of_quarter'], reason: why);
      expect(l.weekdayName, r['weekday_name'], reason: why);
      expect(l.leapWeek, r['leap_week'], reason: why);
      final t = EmtInstant.fromWeekYearDay(y, d, emtNanosPerDay - 1);
      expect(t.labels, l, reason: why);
      expect([t.isoWeek, t.isoWeekday, t.quarterNumber, t.weekOfQuarter],
          [l.isoWeek, l.isoWeekday, l.quarterNumber, l.weekOfQuarter]);
      expect(t.weekdayName, l.weekdayName);
      for (final e in styles.entries) {
        final text = r[e.key] as String;
        expect(emtWords(y, d, e.value), text, reason: why);
        expect(t.words(e.value), text, reason: why);
        if (e.value != EmtWordsStyle.display) {
          expect(emtParseWords(text), (weekYear: y, day: d), reason: text);
          expect(EmtInstant.parseWords(text), t.startOfDay, reason: text);
        }
      }
      expect(t.words(), r['quarter']);
      if (r['quarter_number'] == 4 && !(r['leap_week'] as bool)) {
        final autumn = (r['season'] as String).replaceFirst('Fall', 'Autumn');
        expect(emtParseWords(autumn), (weekYear: y, day: d), reason: autumn);
      }
    }
    for (final s in strings(v, 'words_bad', 17)) {
      expect(() => emtParseWords(s), throwsA(isA<EmtFormatException>()),
          reason: jsonEncode(s));
    }
    // Spec examples, and the edges of the ordinal rule.
    expect(emtWords(2026, 94, EmtWordsStyle.season),
        'the 1st Thursday of Spring 2026');
    expect(EmtInstant.parseWords('the 1st Thursday of Spring 2026').date(),
        '2026@094');
    expect(
        [1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 52, 53, 101, 111, 112]
            .map(emtOrdinal),
        [
          '1st',
          '2nd',
          '3rd',
          '4th',
          '11th',
          '12th',
          '13th',
          '21st',
          '22nd',
          '23rd',
          '52nd',
          '53rd',
          '101st',
          '111th',
          '112th'
        ]);
    for (final bad in [
      'the 13st Monday of Q1 2026',
      'the 22th Monday of 2026',
      '1000000000 day 000',
      'the 1st Monday of Q1 -0000',
      'leap Monday 2025',
      'Monday of week 53, 2025',
      'the 1st Monday of Q1 2026\n',
      '',
    ]) {
      expect(() => emtParseWords(bad), throwsA(isA<EmtFormatException>()),
          reason: jsonEncode(bad));
    }
    expect(() => emtWords(2025, 364), throwsRangeError);
  });

  test('recur_quarter, recur_year, next_quarterly', () {
    for (final r in rows(v, 'recur_quarter', 60)) {
      expect(
          emtNthWeekdayOfQuarter(
              r['week_year'] as int,
              r['quarter_number'] as int,
              r['n'] as int,
              r['iso_weekday'] as int),
          r['day'],
          reason: '$r');
    }
    for (final r in rows(v, 'recur_year', 25)) {
      expect(
          emtNthWeekdayOfYear(
              r['week_year'] as int, r['n'] as int, r['iso_weekday'] as int),
          r['day'],
          reason: '$r');
    }
    for (final r in rows(v, 'next_quarterly', 60)) {
      final after = EmtInstant.fromUnixNanoseconds(big(r['after_unix_ns']));
      final n = r['n'] as int, wd = r['iso_weekday'] as int;
      expect(emtNextQuarterly(after, n, wd).unixNanoseconds,
          big(r['next_unix_ns']),
          reason: '$r');
      expect(
          after.nextQuarterly(n, wd).unixNanoseconds, big(r['next_unix_ns']));
    }
    // "Every third Monday of the quarter" falls on days 014, 105, 196, 287 (SPEC 3a).
    expect([for (var q = 1; q <= 4; q++) emtNthWeekdayOfQuarter(2031, q, 3, 1)],
        [14, 105, 196, 287]);
    expect(emtNthWeekdayOfQuarter(2026, 2, -1, 5),
        emtNthWeekdayOfQuarter(2026, 2, 13, 5));
    for (final bad in [
      () => emtNthWeekdayOfQuarter(2026, 0, 1, 1),
      () => emtNthWeekdayOfQuarter(2026, 5, 1, 1),
      () => emtNthWeekdayOfQuarter(2026, 1, 0, 1),
      () => emtNthWeekdayOfQuarter(2026, 1, 14, 1),
      () => emtNthWeekdayOfQuarter(2026, 1, -14, 1),
      () => emtNthWeekdayOfQuarter(2026, 1, 1, 0),
      () => emtNthWeekdayOfQuarter(2026, 1, 1, 8),
      () => emtNthWeekdayOfYear(2025, 53, 1),
      () => emtNthWeekdayOfYear(2025, -53, 1),
      () => emtNthWeekdayOfYear(2025, 0, 1),
    ]) {
      expect(bad, throwsRangeError);
    }
    expect(emtNthWeekdayOfYear(2026, 53, 1), 364);
    expect(emtNthWeekdayOfYear(2026, -53, 1), 0);
  });

  test('units and duration_units (dd, cd)', () {
    final byName = {
      'DAY': emtDay,
      'DECIDAY': emtDeciday,
      'CENTIDAY': emtCentiday,
      'MILLIDAY': emtMilliday,
      'MICRODAY': emtMicroday,
    };
    final units = rows(v, 'units', 5);
    for (final (k, r) in units.indexed) {
      final u = EmtDurationUnit.values[k];
      expect(BigInt.from(byName[r['name']]!), big(r['ns']), reason: '$r');
      expect(u.suffix, r['symbol']);
      expect(BigInt.from(u.nanoseconds), big(r['ns']));
      expect(emtDurationToNanoseconds(u.duration), big(r['ns']));
      expect(EmtDurationUnit.fromSymbol(r['symbol'] as String), u);
    }
    expect(EmtDurationUnit.fromSymbol('µd'), EmtDurationUnit.microdays);
    expect(EmtDurationUnit.fromSymbol('h'), isNull);
    for (final c in rows(v, 'duration_units', 52)) {
      final ns = big(c['ns']);
      for (final (key, unit, p) in [
        ('dd0', EmtDurationUnit.decidays, 0),
        ('dd3', EmtDurationUnit.decidays, 3),
        ('dd13', EmtDurationUnit.decidays, 13),
        ('cd0', EmtDurationUnit.centidays, 0),
        ('cd2', EmtDurationUnit.centidays, 2),
        ('cd12', EmtDurationUnit.centidays, 12),
      ]) {
        final text = c[key] as String;
        expect(emtFormatDuration(ns, unit: unit, precision: p), text,
            reason: '${c['ns']} $key');
        expect(emtParseDuration(text), big(c['parsed_$key']), reason: text);
      }
    }
    // The default output is unchanged.
    expect(emtFormatDuration(BigInt.from(emtCentiday) * BigInt.two), '0.020d');
  });

  test('duration_words, duration_words_ok, duration_words_bad', () {
    for (final c in rows(v, 'duration_words', 50)) {
      final ns = big(c['ns']);
      expect(emtDurationWords(ns), c['auto_short'], reason: '${c['ns']}');
      expect(emtDurationWords(ns, style: EmtDurationStyle.formal),
          c['auto_formal'],
          reason: '${c['ns']}');
      for (final (sym, unit, p) in [
        ('cd0', EmtDurationUnit.centidays, 0),
        ('cd2', EmtDurationUnit.centidays, 2),
        ('dd1', EmtDurationUnit.decidays, 1),
        ('d3', EmtDurationUnit.days, 3),
        ('md0', EmtDurationUnit.millidays, 0),
        ('ud0', EmtDurationUnit.microdays, 0),
      ]) {
        for (final (name, style) in [
          ('short', EmtDurationStyle.short),
          ('formal', EmtDurationStyle.formal)
        ]) {
          final text = c['${name}_$sym'] as String;
          expect(emtDurationWords(ns, unit: unit, style: style, precision: p),
              text,
              reason: '${c['ns']} ${name}_$sym');
          // Reading back gives the earliest instant of the interval, as for symbols.
          expect(emtParseDurationWords(text),
              emtParseDuration(emtFormatDuration(ns, unit: unit, precision: p)),
              reason: text);
        }
      }
    }
    for (final c in rows(v, 'duration_words_ok', 19)) {
      expect(emtParseDurationWords(c['input'] as String), big(c['ns']),
          reason: '${c['input']}');
    }
    for (final s in strings(v, 'duration_words_bad', 24)) {
      expect(() => emtParseDurationWords(s), throwsA(isA<EmtFormatException>()),
          reason: jsonEncode(s));
    }
    // SPEC 3b examples: 30 minutes, 3 hours, 36 hours.
    final minute = BigInt.from(60000000000);
    expect(emtDurationWords(minute * BigInt.from(30)), '2 centi');
    expect(emtDurationWords(minute * BigInt.from(180)), '1 deci');
    expect(emtDurationWords(minute * BigInt.from(36 * 60)), '1 day');
    expect(
        emtDurationWords(BigInt.from(emtDay),
            style: EmtDurationStyle.formal, precision: 1),
        '1.0 days');
  });

  test('moons and moons_bad', () {
    for (final r in rows(v, 'moons', 377)) {
      final y = r['week_year'] as int, d = r['day'] as int;
      final why = '$y@$d';
      final l = emtLabels(y, d);
      expect([l.moon, l.dayOfMoon], [r['moon'], r['day_of_moon']], reason: why);
      final t = EmtInstant.fromWeekYearDay(y, d, 1);
      expect([t.moon, t.dayOfMoon], [r['moon'], r['day_of_moon']], reason: why);
      expect(emtWords(y, d, EmtWordsStyle.moon), r['words'], reason: why);
      expect(t.words(EmtWordsStyle.moon), r['words'], reason: why);
      expect(emtParseWords(r['words'] as String), (weekYear: y, day: d),
          reason: why);
    }
    for (final s in strings(v, 'moons_bad', 14)) {
      expect(() => emtParseWords(s), throwsA(isA<EmtFormatException>()),
          reason: jsonEncode(s));
    }
    expect(emtWords(2026, 346, EmtWordsStyle.moon), 'moon 13, day 11, 2026');
    expect(emtWords(2026, 94, EmtWordsStyle.moon), 'moon 4, day 11, 2026');
  });

  test('spoken', () {
    for (final c in rows(v, 'spoken', 1000)) {
      final md = c['millidays'] as int;
      expect(emtSpoken(md), c['text']);
      final t = EmtInstant.fromUnixDay(
          20000, md * (emtNanosPerDay ~/ 1000) + 86399999999);
      expect([t.millidays, t.spoken()], [md, c['text']]);
    }
    expect(() => emtSpoken(-1), throwsRangeError);
    expect(() => emtSpoken(1000), throwsRangeError);
  });

  test('properties: format, parse, round trip at every precision', () {
    final rng = Rng(20261210);
    final first = EmtInstant.min.unixDay,
        span = EmtInstant.max.unixDay - first + 1;
    for (var k = 0; k < (platformName == 'vm' ? 40000 : 10000); k++) {
      final int unixDay;
      switch (rng.below(4)) {
        case 0:
          unixDay = 20000 + rng.below(2000);
        case 1:
          unixDay = -2600000 + rng.below(9200000);
        case 2:
          unixDay =
              (rng.below(2) == 0 ? 0 : -emtMjdUnixEpoch) + rng.below(7) - 3;
        default:
          unixDay = first + rng.below(span);
      }
      final int tod;
      switch (rng.below(5)) {
        case 0:
          tod = 0;
        case 1:
          tod = emtNanosPerDay - 1 - rng.below(3);
        case 2:
          tod = rng.below(86400) * 1000000000;
        default:
          tod = rng.below(emtNanosPerDay);
      }
      final t = EmtInstant.fromUnixDay(unixDay, tod);
      final p = rng.below(19);
      final pow = BigInt.from(10).pow(p);
      // The reference formula for the fraction digits.
      final frac = p == 0
          ? ''
          : (BigInt.from(tod) * pow ~/ day).toString().padLeft(p, '0');
      final stamp = t.stamp(p);
      expect(stamp.endsWith(p == 0 ? t.date() : '.$frac'), isTrue,
          reason: stamp);
      expect(EmtInstant.fromUnixNanoseconds(t.unixNanoseconds), t);
      expect(EmtInstant.fromWeekYearDay(t.weekYear, t.day, t.nsOfDay), t);
      // The reference formula for the MJD: floor((ns + epoch) * 10^p / day).
      final num =
          (t.unixNanoseconds + BigInt.from(emtMjdUnixEpoch) * day) * pow;
      final units = (num - num % day) ~/ day;
      final mag = units.abs();
      final want =
          'mjd${units.isNegative ? '-' : ''}${mag ~/ pow}${p > 0 ? '.${(mag % pow).toString().padLeft(p, '0')}' : ''}';
      expect(t.mjd(p), want);
      for (final text in [stamp, t.restricted(p), t.mjd(p)]) {
        final back = EmtInstant.parse(text);
        final diff = t.difference(back);
        expect(diff >= BigInt.zero && diff * pow < day, isTrue, reason: text);
        if (p >= 14) expect(back, t, reason: text);
        expect(
            text.startsWith('mjd')
                ? back.mjd(p)
                : (text.contains('@') ? back.stamp(p) : back.restricted(p)),
            text);
      }
      expect(emtIsStamp(stamp), isTrue);
      expect(
          emtIsStamp(t.restricted(p)) ||
              emtIsStamp(t.short(p)) ||
              emtIsStamp(t.mjd(p)),
          isFalse);
      if (p >= 3) {
        final back = emtParseTime(t.time(p));
        expect(back <= tod && (p < 14 || back == tod), isTrue,
            reason: t.time(p));
      }
      if (p >= 1) expect(t.clock(p), '.$frac');
    }
  });

  test('arithmetic, ordering and ranges', () {
    final t = EmtInstant.parse('2026@346.534');
    expect(t.unixNanoseconds, BigInt.parse('1796906937600000000'));
    expect(t.add(const Duration(seconds: 86400 * 466 ~/ 1000)).stamp(3),
        '2026@346.999');
    expect(
        t
            .addNanoseconds(BigInt.from(466) * BigInt.from(86400000000))
            .toString(),
        '2026@347.00000');
    expect(
        t.addNanoseconds(-BigInt.from(535) * BigInt.from(86400000000)).stamp(3),
        '2026@345.999');
    expect(t.addDays(25).stamp(3), '2027@000.534');
    expect(t.addDays(1).difference(t), day);
    expect(t.startOfDay.stamp(9), '2026@346.000000000');
    expect(
        t < t.addDays(1) &&
            t.addDays(1) > t &&
            t <= t &&
            t >= t &&
            t == EmtInstant.parse('mjd61384.534'),
        isTrue);
    expect({t, EmtInstant.parse('2026emt346.534')}.length, 1);
    expect([t.addDays(1), t]..sort(), [t, t.addDays(1)]);
    expect(() => EmtInstant.max.addNanoseconds(BigInt.one), throwsRangeError);
    expect(() => EmtInstant.min.addDays(-1), throwsRangeError);
    expect(
        [EmtInstant.min.weekYear, EmtInstant.min.day, EmtInstant.max.weekYear],
        [emtMinWeekYear, 0, emtMaxWeekYear]);
    expect(EmtInstant.max.stamp(18), '999999999@363.999999999999988425');
    expect(
        EmtInstant.parse('999999999@363.999999999999999999'), EmtInstant.max);
    expect(EmtInstant.unixEpoch.stamp(3), '1970@003.000');
    for (final bad in [
      '1000000000@000',
      '-1000000000@000',
      'mjd9999999999999999999',
      'mjd400000000000'
    ]) {
      expect(
          () => EmtInstant.parse(bad),
          throwsA(isA<EmtFormatException>()
              .having((e) => e.outOfRange, 'outOfRange', true)));
    }
    expect(() => t.stamp(19), throwsRangeError);
    expect(() => t.time(2), throwsRangeError);
    expect(() => t.clock(0), throwsRangeError);
    // 1 January 2027 is in week-year 2026.
    final newYear = EmtInstant.fromDateTime(DateTime.utc(2027, 1, 1));
    expect([
      newYear.date(),
      newYear.weekYear,
      newYear.leapWeek,
      newYear.quarter,
      newYear.week
    ], [
      '2026@368',
      2026,
      true,
      4,
      52
    ]);
    expect(newYear.plusYears(1).date(), '2027@363');
    // Review item 10: an expected condition is an Exception, not an Error.
    expect(() => newYear.plusYears(1, clamp: false),
        throwsA(isA<EmtRangeException>()));
    expect(() => newYear.plusYears(1, clamp: false), isNot(throwsRangeError));
    // Review item 12: fromJson is the inverse of toJson.
    expect(EmtInstant.fromJson(t.toJson()), t);
    expect(
        [for (var y = 2000; y < 2400; y++) emtIsLongYear(y)]
            .where((x) => x)
            .length,
        71);
    expect(
        () => EmtInstant.parse('20100@000').addDays(40000000).toDateTime().year,
        returnsNormally);
    expect(() => EmtInstant.max.toDateTime(), throwsRangeError);
    expect(EmtInstant.now() > t.addDays(-400), isTrue);
    // A local DateTime gives the same instant as the UTC one.
    final utc = DateTime.utc(2026, 12, 10, 12, 48, 57, 600);
    expect(EmtInstant.fromDateTime(utc), t);
    expect(EmtInstant.fromDateTime(utc.toLocal()), t);
    expect(t.toDateTime(), utc);
  });

  // SPEC section 4: a stamp must not be classified as an e-mail address, URL, host or mention.
  test('interoperability guards', () {
    for (final s in ['2026@346.534', '2026@046.534', '2026@100.5']) {
      expect(emtIsStamp(s), isTrue);
      // Dart's own URI parser reads a stamp after "//" as userinfo and host.
      expect(Uri.parse('http://$s/').userInfo, '2026');
    }
    for (final s in [
      'user@example.com',
      '2026@example.com',
      'a@b',
      '@346.534',
      '2026emt346.534',
      '2025@364',
      '',
      '2026@346.534 '
    ]) {
      expect(emtIsStamp(s), isFalse, reason: s);
    }
    final t = EmtInstant.parse('2026@046.534');
    expect(t.url(3), Uri.encodeQueryComponent(t.stamp(3)));
    final uri =
        Uri.parse('https://earthmetrictime.org/at/${t.url(3)}?t=${t.url(3)}');
    expect([
      uri.userInfo,
      uri.host,
      uri.pathSegments.last,
      uri.queryParameters['t']
    ], [
      '',
      'earthmetrictime.org',
      '2026@046.534',
      '2026@046.534'
    ]);
    expect(EmtInstant.parseUrl(t.url(3)), t);
  });
}
