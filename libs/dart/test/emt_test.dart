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
  final day = BigInt.from(nanosPerDay);

  test('vectors are draft 4 or later ($platformName)', () {
    expect(
        v.keys,
        containsAll([
          'instants',
          'roundtrip',
          'duration_ok',
          'duration_bad',
          'spoken'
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
      expect(parseTime(r['time5'] as String) <= t.nsOfDay, isTrue);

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
      expect(BigInt.from(parseTime(c['input'] as String)), big(c['ns_of_day']),
          reason: '${c['input']}');
    }
    for (final s in strings(v, 'time_bad', 17)) {
      expect(() => parseTime(s), throwsA(isA<EmtFormatException>()),
          reason: jsonEncode(s));
    }
  });

  test('years and plus_years', () {
    for (final c in rows(v, 'years', 863)) {
      final y = c['week_year'] as int, length = c['length'] as int;
      expect(yearStart(y), c['start_unix_day']);
      expect(yearLength(y), length);
      expect(isLongYear(y), length == 371);
      final first = EmtInstant.fromWeekYearDay(y, 0);
      expect([first.unixDay, first.weekday], [c['start_unix_day'], 0]);
      final last = EmtInstant.fromWeekYearDay(y, length - 1, nanosPerDay - 1);
      expect([last.weekYear, last.day, last.weekday], [y, length - 1, 6]);
      expect(() => EmtInstant.fromWeekYearDay(y, length), throwsRangeError);
    }
    for (final c in rows(v, 'plus_years', 9)) {
      final y = c['week_year'] as int,
          d = c['day'] as int,
          n = c['years'] as int;
      final r = plusYears(y, d, n);
      expect([r.weekYear, r.day, r.clamped],
          [c['result_week_year'], c['result_day'], c['clamped']]);
      if (c['clamped'] as bool) {
        expect(() => plusYears(y, d, n, clamp: false), throwsRangeError);
      } else {
        expect(plusYears(y, d, n, clamp: false).day, c['result_day']);
      }
      final to = EmtInstant.fromWeekYearDay(y, d, 46137600000000).plusYears(n);
      expect([to.weekYear, to.day, to.nsOfDay],
          [c['result_week_year'], c['result_day'], 46137600000000]);
    }
  });

  test('durations, duration_ok, duration_bad', () {
    for (final c in rows(v, 'durations', 9)) {
      final ns = big(c['ns']);
      expect(formatDuration(ns), c['d3']);
      expect(formatDuration(ns, precision: 6), c['d6']);
      expect(formatDuration(ns, unit: DurationUnit.millidays, precision: 1),
          c['md1']);
      expect(formatDuration(ns, unit: DurationUnit.millidays, precision: 0),
          c['md0']);
      expect(formatDuration(ns, unit: DurationUnit.microdays, precision: 0),
          c['ud0']);
    }
    for (final c in rows(v, 'duration_ok', 17)) {
      expect(parseDuration(c['input'] as String), big(c['ns']),
          reason: '${c['input']}');
    }
    for (final s in strings(v, 'duration_bad', 20)) {
      expect(() => parseDuration(s), throwsA(isA<EmtFormatException>()),
          reason: jsonEncode(s));
    }
    expect(
        formatDuration(durationToNanoseconds(const Duration(minutes: 90)),
            precision: 4),
        '0.0625d');
  });

  test('duration_roundtrip: the smallest magnitude in the named interval', () {
    for (final c in rows(v, 'duration_roundtrip', 200)) {
      final ns = big(c['ns']);
      for (final (key, unit, p) in [
        ('d18', DurationUnit.days, 18),
        ('d14', DurationUnit.days, 14),
        ('md15', DurationUnit.millidays, 15),
        ('ud12', DurationUnit.microdays, 12),
        ('d6', DurationUnit.days, 6),
      ]) {
        final text = c[key] as String, want = big(c['parsed_$key']);
        expect(formatDuration(ns, unit: unit, precision: p), text);
        expect(parseDuration(text), want, reason: text);
        final again = formatDuration(want, unit: unit, precision: p);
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
      expect(parseTime(c['time18'] as String), t.nsOfDay);
      expect(EmtInstant.parse(jsonDecode(jsonEncode(t)) as String), t);
    }
  });

  test('spoken', () {
    for (final c in rows(v, 'spoken', 1000)) {
      final md = c['millidays'] as int;
      expect(emtSpoken(md), c['text']);
      final t = EmtInstant.fromUnixDay(
          20000, md * (nanosPerDay ~/ 1000) + 86399999999);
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
          unixDay = (rng.below(2) == 0 ? 0 : -mjdUnixEpoch) + rng.below(7) - 3;
        default:
          unixDay = first + rng.below(span);
      }
      final int tod;
      switch (rng.below(5)) {
        case 0:
          tod = 0;
        case 1:
          tod = nanosPerDay - 1 - rng.below(3);
        case 2:
          tod = rng.below(86400) * 1000000000;
        default:
          tod = rng.below(nanosPerDay);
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
      final num = (t.unixNanoseconds + BigInt.from(mjdUnixEpoch) * day) * pow;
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
      expect(isStamp(stamp), isTrue);
      expect(
          isStamp(t.restricted(p)) || isStamp(t.short(p)) || isStamp(t.mjd(p)),
          isFalse);
      if (p >= 3) {
        final back = parseTime(t.time(p));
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
        [minWeekYear, 0, maxWeekYear]);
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
    expect(() => newYear.plusYears(1, clamp: false), throwsRangeError);
    expect(
        [for (var y = 2000; y < 2400; y++) isLongYear(y)]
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
      expect(isStamp(s), isTrue);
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
      expect(isStamp(s), isFalse, reason: s);
    }
    final t = EmtInstant.parse('2026@046.534');
    expect(t.url(3), Uri.encodeQueryComponent(t.stamp(3)));
    final uri =
        Uri.parse('https://earthmetrictime.com/at/${t.url(3)}?t=${t.url(3)}');
    expect([
      uri.userInfo,
      uri.host,
      uri.pathSegments.last,
      uri.queryParameters['t']
    ], [
      '',
      'earthmetrictime.com',
      '2026@046.534',
      '2026@046.534'
    ]);
    expect(EmtInstant.parseUrl(t.url(3)), t);
  });
}
