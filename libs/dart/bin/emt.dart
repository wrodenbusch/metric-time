// emt: converts between Unix nanoseconds and Earth Metric Time.
//
//   emt now [-p N] [-form F]             the current stamp
//   emt format [-p N] [-form F] UNIX_NS  format an instant (any size of integer)
//   emt parse STRING                     stamp, restricted or MJD form -> Unix nanoseconds
//   emt time STRING                      a time alone ("534emt") -> nanoseconds of the day
//   emt words [-style S] STAMP           the date in words (styles: day, quarter, season,
//                                        year, week, display; default quarter)
//   emt unwords "TEXT"                   a date in words -> its stamp ("2026@346")
//   emt batch                            one tab-separated request per line on stdin
//
// Forms: stamp, date, restricted, url, short, time, clock, mjd.
import 'dart:convert';
import 'dart:io';

import 'package:earthmetrictime/earthmetrictime.dart';

final _integer = RegExp(r'^-?[0-9]+$');

BigInt integer(String s) => _integer.hasMatch(s)
    ? BigInt.parse(s)
    : throw FormatException('not an integer', s);

String format(EmtInstant t, String form, int p) => switch (form) {
      'stamp' => t.stamp(p),
      'date' => t.date(),
      'restricted' => t.restricted(p),
      'url' => t.url(p),
      'short' => t.short(p),
      'time' => t.time(p),
      'clock' => t.clock(p),
      'mjd' => t.mjd(p),
      _ => throw FormatException('unknown form', form),
    };

final _int64Min = -(BigInt.one << 63),
    _int64Max = (BigInt.one << 63) - BigInt.one;

/// One line of the batch protocol shared by every language's tool, so that they can be
/// tested against each other and against the reference.
String request(String line) {
  final p = line.split('\t');
  switch (p) {
    case ['format', final form, final prec, final ns]:
      return format(EmtInstant.fromUnixNanoseconds(integer(ns)), form,
          integer(prec).toInt());
    case ['parse', final s]:
      return EmtInstant.parse(s).unixNanoseconds.toString();
    case ['parseurl', final s]:
      return EmtInstant.parseUrl(s).unixNanoseconds.toString();
    case ['time', final s]:
      return emtParseTime(s).toString();
    case ['fields', final ns]:
      final t = EmtInstant.fromUnixNanoseconds(integer(ns));
      return '${t.weekYear} ${t.day} ${t.nsOfDay} ${t.weekday} ${t.week} ${t.quarter} '
          '${t.leapWeek ? 1 : 0} ${t.longYear ? 1 : 0} ${t.mjdDay}';
    case ['duration', final unit, final prec, final ns]:
      final u = EmtDurationUnit.values.firstWhere((u) => u.suffix == unit);
      return emtFormatDuration(integer(ns),
          unit: u, precision: integer(prec).toInt());
    case ['parseduration', final s]:
      final ns = emtParseDuration(
          s); // the shared protocol answers in int64 nanoseconds
      if (ns < _int64Min || ns > _int64Max) throw RangeError('beyond int64');
      return ns.toString();
    case ['spoken', final n]:
      return emtSpoken(integer(n).toInt());
    case ['plusyears', final ns, final n, final mode]
        when mode == 'clamp' || mode == 'error':
      final years = integer(n);
      if (years.abs() > BigInt.from(2 * emtMaxWeekYear))
        throw RangeError('years');
      return EmtInstant.fromUnixNanoseconds(integer(ns))
          .plusYears(years.toInt(), clamp: mode == 'clamp')
          .unixNanoseconds
          .toString();
  }
  throw const FormatException('bad request');
}

void main(List<String> args) {
  var precision = -1;
  var form = 'stamp';
  var style = 'quarter';
  final rest = <String>[];
  for (var k = 1; k < args.length; k++) {
    if ((args[k] == '-p' || args[k] == '--p') && k + 1 < args.length) {
      precision = int.parse(args[++k]);
    } else if ((args[k] == '-form' || args[k] == '--form') &&
        k + 1 < args.length) {
      form = args[++k];
    } else if ((args[k] == '-style' || args[k] == '--style') &&
        k + 1 < args.length) {
      style = args[++k];
    } else {
      rest.add(args[k]);
    }
  }
  if (precision < 0)
    precision = (form == 'time' || form == 'clock' || form == 'short') ? 3 : 5;
  try {
    switch ((args.isEmpty ? '' : args[0], rest)) {
      case ('now', []):
        print(format(EmtInstant.now(), form, precision));
      case ('format', [final ns]):
        print(format(
            EmtInstant.fromUnixNanoseconds(integer(ns)), form, precision));
      case ('parse', [final s]):
        print(EmtInstant.parse(s).unixNanoseconds);
      case ('time', [final s]):
        print(emtParseTime(s));
      case ('words', [final s]):
        final st = EmtWordsStyle.values.where((v) => v.name == style);
        if (st.isEmpty) throw FormatException('unknown style', style);
        print(EmtInstant.parse(s).words(st.first));
      case ('unwords', [final s]):
        print(EmtInstant.parseWords(s).date());
      case ('batch', []):
        final out = StringBuffer();
        for (String? line;
            (line = stdin.readLineSync(encoding: utf8)) != null;) {
          try {
            out.writeln(request(line!));
          } on Object {
            // FormatException, RangeError, StateError (unknown unit): all are "ERR".
            out.writeln('ERR');
          }
          if (out.length > 1 << 16) {
            stdout.write(out);
            out.clear();
          }
        }
        stdout.write(out);
      default:
        stderr.writeln(
            'usage: emt now|format|parse|time|words|unwords|batch [-p N] [-form F] [-style S] [ARG]');
        exitCode = 2;
    }
  } on FormatException catch (e) {
    stderr.writeln('emt: ${e.message}');
    exitCode = 1;
  } on RangeError catch (e) {
    stderr.writeln('emt: $e');
    exitCode = 1;
  }
}
