/// Earth Metric Time (https://earthmetrictime.org): one decimal clock and one calendar
/// for the whole Earth.
///
///     2026@346.534    week-year 2026, day 346, 53.4 % of the UTC day elapsed
///     534emt          the time of day alone
///
/// ```dart
/// final t = EmtInstant.parse('2026@346.534');
/// print(t);                      // 2026@346.53400
/// print(t.stamp(3));             // 2026@346.534
/// print(t.time());               // 534emt
/// print('${t.weekYear} ${t.day} ${t.weekday}');   // 2026 346 3
/// print(t.words());              // the 11th Thursday of Q4 2026
/// print(t.words(EmtWordsStyle.display));   // Thursday · week 50 · Q4
/// ```
///
/// The year of an EMT date is the ISO 8601 week-numbering year, **not** the Gregorian
/// year: 1 January 2027 is `2026@368`. The accessor is therefore [EmtInstant.weekYear]
/// and nothing here is called plain `year`.
///
/// The fields `day`, `week`, `weekday` and `quarter` count from 0, for arithmetic.
/// Displays use the 1-based labels of SPEC section 3a instead: [EmtInstant.isoWeek]
/// (1-53), [EmtInstant.isoWeekday] (1 = Monday), [EmtInstant.quarterNumber] (1-4) and
/// [EmtInstant.weekOfQuarter] (1-13); the leap week has no quarter.
///
/// Every top-level name starts with `emt`/`Emt` so that importing this library does not
/// crowd an application's namespace.
///
/// ## Integers on the web
///
/// Compiled to JavaScript, a Dart `int` is a double and is exact only up to 2^53.
/// Nanoseconds since 1970 pass 2^53 after 104 days, so this library never holds them in
/// an `int`: an [EmtInstant] stores a Unix day number and the nanoseconds of that day
/// (both far below 2^53), and anything larger is a [BigInt]. The same code therefore
/// gives identical results on the VM, in Flutter and on the web. There is no floating
/// point in the library.
library;

/// The length of every EMT day in nanoseconds: exactly 86 400 SI seconds.
const int emtNanosPerDay = 86400000000000;

/// The Modified Julian Date of 1970-01-01.
const int emtMjdUnixEpoch = 40587;

/// The largest number of fraction digits that can be formatted or parsed.
const int emtMaxPrecision = 18;

/// The supported range of week-years.
const int emtMinWeekYear = -999999999;
const int emtMaxWeekYear = 999999999;

final BigInt _nsPerDay = BigInt.from(emtNanosPerDay);

/// Thrown for a string that is not strictly valid, or names a day that does not exist.
class EmtFormatException extends FormatException {
  /// True when the string is well formed but the value is out of range (for example
  /// `2025@364`: 2025 is a short year).
  final bool outOfRange;
  const EmtFormatException(super.message, super.source,
      {this.outOfRange = false});
}

/// Thrown by year arithmetic with `clamp: false` when the same day number does not
/// exist in the target week-year (a leap-week day landing in a short year). This is an
/// expected condition for callers to handle, so it is an [Exception], not an [Error].
class EmtRangeException implements Exception {
  final String message;
  const EmtRangeException(this.message);
  @override
  String toString() => 'EmtRangeException: $message';
}

// ---------- calendar arithmetic (all divisions are FLOOR divisions) ----------
//
// Dart's `~/` truncates toward zero, but `%` is always non-negative for a positive
// divisor, so floor(a / b) is (a - a % b) ~/ b, which is exact on the VM and the web.

int _floorDiv(int a, int b) => (a - a % b) ~/ b;

int _daysFromCivil(int y, int m, int d) {
  if (m <= 2) y -= 1;
  final era = _floorDiv(y, 400);
  final yoe = y - era * 400;
  final doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) ~/ 5 + d - 1;
  final doe = yoe * 365 + yoe ~/ 4 - yoe ~/ 100 + doy;
  return era * 146097 + doe - 719468;
}

int _civilYear(int unixDay) {
  final z = unixDay + 719468;
  final era = _floorDiv(z, 146097);
  final doe = z - era * 146097;
  final yoe = (doe - doe ~/ 1460 + doe ~/ 36524 - doe ~/ 146096) ~/ 365;
  final doy = doe - (365 * yoe + yoe ~/ 4 - yoe ~/ 100);
  final mp = (5 * doy + 2) ~/ 153;
  return yoe +
      era * 400 +
      (mp >= 10 ? 1 : 0); // mp >= 10 is January or February
}

int _weekdayOfUnixDay(int unixDay) => (unixDay + 3) % 7; // 0 = Monday

int _yearStart(int weekYear) {
  final jan4 = _daysFromCivil(weekYear, 1, 4);
  return jan4 - _weekdayOfUnixDay(jan4);
}

int _yearLength(int weekYear) =>
    _yearStart(weekYear + 1) - _yearStart(weekYear);

final int _minUnixDay = _yearStart(emtMinWeekYear);
final int _maxUnixDay = _yearStart(emtMaxWeekYear + 1) - 1;

void _checkWeekYear(int weekYear) {
  if (weekYear < emtMinWeekYear || weekYear > emtMaxWeekYear) {
    throw RangeError.range(
        weekYear, emtMinWeekYear, emtMaxWeekYear, 'weekYear');
  }
}

/// The Unix day (days since 1970-01-01) of day 0 of a week-year: the Monday of the week
/// containing 4 January of that Gregorian year.
int emtYearStart(int weekYear) {
  _checkWeekYear(weekYear);
  return _yearStart(weekYear);
}

/// The number of days in a week-year: 364, or 371 in a long year.
int emtYearLength(int weekYear) {
  _checkWeekYear(weekYear);
  return _yearLength(weekYear);
}

/// Whether a week-year has a leap week (371 days). 71 years in every 400 are long.
bool emtIsLongYear(int weekYear) => emtYearLength(weekYear) == 371;

/// The same day number [years] week-years on. A leap-week day (364-370) that lands in a
/// short year becomes day 363 when [clamp] is true (the default) and throws an
/// [EmtRangeException] when it is false. Arguments outside the supported range throw a
/// [RangeError].
({int weekYear, int day, bool clamped}) emtPlusYears(
        int weekYear, int day, int years,
        {bool clamp = true}) =>
    _plusYears(weekYear, day, years, clamp);

({int weekYear, int day, bool clamped}) _plusYears(
    int weekYear, int day, int years, bool clamp) {
  _checkWeekYear(weekYear);
  RangeError.checkValueInInterval(day, 0, _yearLength(weekYear) - 1, 'day');
  if (years.abs() > 2 * emtMaxWeekYear) throw RangeError.value(years, 'years');
  final y = weekYear + years;
  _checkWeekYear(y);
  if (day >= _yearLength(y)) {
    if (!clamp)
      throw EmtRangeException(
          'no such day in target week-year: $y has no day $day');
    return (weekYear: y, day: 363, clamped: true);
  }
  return (weekYear: y, day: day, clamped: false);
}

// ---------- text helpers ----------

/// Exactly [precision] digits of ns / per, truncated. Long division one digit at a time
/// keeps every intermediate value below 2^53.
String _fracDigits(int ns, int per, int precision) {
  final b = StringBuffer();
  for (var k = 0; k < precision; k++) {
    ns *= 10;
    b.write(ns ~/ per);
    ns %= per;
  }
  return b.toString();
}

void _checkPrecision(int precision, int min) {
  if (precision < min || precision > emtMaxPrecision) {
    throw RangeError.range(precision, min, emtMaxPrecision, 'precision');
  }
}

String _yearText(int weekYear) =>
    (weekYear < 0 ? '-' : '') + weekYear.abs().toString().padLeft(4, '0');

/// The earliest whole nanosecond inside [units/scale, (units+1)/scale) days; if the
/// interval is narrower than a nanosecond and contains none, the floor of its start.
BigInt _earliest(BigInt units, BigInt scale) {
  final start = units * _nsPerDay;
  final floor =
      (start - start % scale) ~/ scale; // BigInt % is non-negative here too
  if (start % scale == BigInt.zero) return floor;
  final ceil = floor + BigInt.one;
  return ceil * scale < start + _nsPerDay ? ceil : floor;
}

final RegExp _stampRe =
    RegExp(r'^(-?)([0-9]{4,})(@|emt)([0-9]{3})(?:\.([0-9]{1,18}))?$');
final RegExp _mjdRe =
    RegExp(r'^(?:mjd|MJD ?)(-?)([0-9]+)(?:\.([0-9]{1,18}))?$');
final RegExp _timeRe = RegExp(r'^([0-9]{3})(?:\.([0-9]{1,15}))?(?:emt| EMT)$');
final RegExp _durationRe =
    RegExp(r'^(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|dd|cd|md|ud|µd)$');

// Dart's `$` can match before a final line terminator only in multi-line mode, which
// is not used here; the explicit check below keeps that true on every platform.
RegExpMatch? _fullMatch(RegExp re, String s) {
  final m = re.firstMatch(s);
  return (m != null && m.start == 0 && m.end == s.length) ? m : null;
}

/// A point on the POSIX time scale with nanosecond resolution, read as Earth Metric
/// Time. Immutable; equal instants are `==` and have the same hash code.
final class EmtInstant implements Comparable<EmtInstant> {
  /// The day number counted from 1970-01-01 (negative before it).
  final int unixDay;

  /// Nanoseconds since the day began at 00:00 UTC, `0 <= nsOfDay < emtNanosPerDay`.
  final int nsOfDay;

  const EmtInstant._(this.unixDay, this.nsOfDay);

  /// 1970-01-01T00:00:00Z, which is `1970@003.000`.
  static const EmtInstant unixEpoch = EmtInstant._(0, 0);

  /// The earliest and latest representable instants.
  static final EmtInstant min = EmtInstant._(_minUnixDay, 0);
  static final EmtInstant max = EmtInstant._(_maxUnixDay, emtNanosPerDay - 1);

  /// From a Unix day number and the nanoseconds elapsed in that day.
  factory EmtInstant.fromUnixDay(int unixDay, [int nsOfDay = 0]) {
    if (unixDay < _minUnixDay || unixDay > _maxUnixDay) {
      throw RangeError.range(unixDay, _minUnixDay, _maxUnixDay, 'unixDay');
    }
    RangeError.checkValueInInterval(nsOfDay, 0, emtNanosPerDay - 1, 'nsOfDay');
    return EmtInstant._(unixDay, nsOfDay);
  }

  /// From EMT fields. [day] counts from 0 and must exist in the week-year.
  factory EmtInstant.fromWeekYearDay(int weekYear, int day, [int nsOfDay = 0]) {
    _checkWeekYear(weekYear);
    RangeError.checkValueInInterval(day, 0, _yearLength(weekYear) - 1, 'day');
    return EmtInstant.fromUnixDay(_yearStart(weekYear) + day, nsOfDay);
  }

  /// From nanoseconds since the Unix epoch. A [BigInt] because an `int` cannot hold
  /// them on the web (see the library documentation). Throws a [RangeError] outside
  /// week-years -999,999,999 to 999,999,999.
  factory EmtInstant.fromUnixNanoseconds(BigInt ns) {
    final rem = ns % _nsPerDay; // non-negative
    final day = (ns - rem) ~/ _nsPerDay;
    if (day < BigInt.from(_minUnixDay) || day > BigInt.from(_maxUnixDay)) {
      throw RangeError(
          '$ns ns since the Unix epoch is outside the Earth Metric Time range');
    }
    return EmtInstant._(day.toInt(), rem.toInt());
  }

  /// From a [DateTime]. Whether it is local or UTC is irrelevant: only the instant is
  /// used. Exact (a DateTime has microsecond resolution on the VM, millisecond on the web).
  factory EmtInstant.fromDateTime(DateTime dateTime) {
    final ms = dateTime.millisecondsSinceEpoch;
    final msOfDay = ms % 86400000;
    return EmtInstant._((ms - msOfDay) ~/ 86400000,
        msOfDay * 1000000 + dateTime.microsecond * 1000);
  }

  /// The current instant from the system clock.
  factory EmtInstant.now() => EmtInstant.fromDateTime(DateTime.now());

  /// Parses a stamp (`2026@346.534`), a date (`2026@346`), the restricted form
  /// (`2026emt346.534`) or a labelled day count (`mjd61384.534`, `MJD 61384.534`) and
  /// returns the earliest nanosecond inside the interval it names (for up to 11
  /// fraction digits that is exactly the interval's start), so `parse(t.stamp(p)) == t`
  /// for `p >= 14` and a parsed string formats back to itself.
  ///
  /// Parsing is strict: the whole string must match, with no surrounding white space,
  /// no sign on non-negative years, ASCII digits only, and the day must exist in that
  /// week-year. The short form (`@346.534`), the clock form (`.534`), a time alone
  /// (`534emt`) and the URL form (see [parseUrl]) are rejected with an
  /// [EmtFormatException].
  static EmtInstant parse(String s) {
    var m = _fullMatch(_stampRe, s);
    if (m != null) {
      final sign = m[1]!, y = m[2]!, d = m[4]!, f = m[5];
      if ((y.length > 4 && y.startsWith('0')) ||
          (sign.isNotEmpty && BigInt.parse(y) == BigInt.zero)) {
        throw EmtFormatException('non-canonical year', s);
      }
      if (y.length > 9)
        throw EmtFormatException('week-year out of range', s, outOfRange: true);
      final weekYear = sign.isEmpty ? int.parse(y) : -int.parse(y);
      final day = int.parse(d);
      if (day >= _yearLength(weekYear)) {
        throw EmtFormatException('no day $day in week-year $weekYear', s,
            outOfRange: true);
      }
      final ns = f == null
          ? 0
          : _earliest(BigInt.parse(f), BigInt.from(10).pow(f.length)).toInt();
      return EmtInstant._(_yearStart(weekYear) + day, ns);
    }
    m = _fullMatch(_mjdRe, s);
    if (m != null) {
      final sign = m[1]!, n = m[2]!, f = m[3] ?? '';
      if (n.length > 1 && n.startsWith('0'))
        throw EmtFormatException('non-canonical day count', s);
      var units = BigInt.parse(n + f);
      if (sign.isNotEmpty) {
        if (units == BigInt.zero) throw EmtFormatException('negative zero', s);
        units = -units;
      }
      if (n.length > 15)
        throw EmtFormatException('day count out of range', s, outOfRange: true);
      final ns = _earliest(units, BigInt.from(10).pow(f.length)) -
          BigInt.from(emtMjdUnixEpoch) * _nsPerDay;
      try {
        return EmtInstant.fromUnixNanoseconds(ns);
      } on RangeError {
        throw EmtFormatException('day count out of range', s, outOfRange: true);
      }
    }
    throw EmtFormatException('not an Earth Metric Time string', s);
  }

  /// For `jsonDecode` / `json_serializable`: the inverse of [toJson] (same as [parse]).
  factory EmtInstant.fromJson(String s) => parse(s);

  /// [parse], returning null instead of throwing.
  static EmtInstant? tryParse(String s) {
    try {
      return parse(s);
    } on FormatException {
      return null;
    }
  }

  /// [parse] that also accepts the URL spelling `2026%40346.534`.
  static EmtInstant parseUrl(String s) => parse(s.replaceFirst('%40', '@'));

  // ----- conversion -----

  /// Nanoseconds since the Unix epoch.
  BigInt get unixNanoseconds =>
      BigInt.from(unixDay) * _nsPerDay + BigInt.from(nsOfDay);

  /// As a UTC [DateTime], truncated to its resolution (microseconds on the VM,
  /// milliseconds on the web). Throws a [RangeError] beyond DateTime's range of
  /// 100,000,000 days either side of 1970.
  DateTime toDateTime() {
    if (unixDay.abs() >= 100000000)
      throw RangeError.value(unixDay, 'unixDay', 'outside the DateTime range');
    final micros = nsOfDay ~/ 1000;
    return DateTime.fromMillisecondsSinceEpoch(
            unixDay * 86400000 + micros ~/ 1000,
            isUtc: true)
        .add(Duration(microseconds: micros % 1000));
  }

  // ----- fields -----

  /// The whole Modified Julian Date.
  int get mjdDay => unixDay + emtMjdUnixEpoch;

  /// 0 = Monday ... 6 = Sunday. (Note: `DateTime.weekday` is 1 = Monday ... 7 = Sunday.)
  int get weekday => _weekdayOfUnixDay(unixDay);

  /// The ISO 8601 week-numbering year. **Not** the Gregorian year.
  int get weekYear =>
      _civilYear(unixDay - weekday + 3); // the year of this week's Thursday

  /// Day of the week-year, counting from 0 (0-363, or 0-370 in a long year).
  int get day => unixDay - _yearStart(weekYear);

  /// Week of the week-year, counting from 0. The ISO week number is `week + 1`.
  int get week => day ~/ 7;

  /// The 91-day quarter, 0-3; 4 means the leap week, which belongs to no quarter.
  int get quarter => day ~/ 91;

  /// Whether the instant falls in the leap week (days 364-370).
  bool get leapWeek => day >= 364;

  // ----- 1-based display labels (SPEC section 3a) -----

  /// The ISO 8601 week number, 1-53 (`week + 1`). For display.
  int get isoWeek => week + 1;

  /// 1 = Monday ... 7 = Sunday, as in ISO 8601 and `DateTime.weekday`. For display.
  int get isoWeekday => weekday + 1;

  /// The quarter for display, 1-4, or null in the leap week.
  int? get quarterNumber => leapWeek ? null : quarter + 1;

  /// The week within the quarter for display, 1-13, or null in the leap week.
  int? get weekOfQuarter => leapWeek ? null : (day % 91) ~/ 7 + 1;

  /// The four-week moon for display, 1-13, or null in the leap week (SPEC 3a, draft 7).
  int? get moon => leapWeek ? null : day ~/ 28 + 1;

  /// The day of the moon for display, 1-28, or null in the leap week. Every moon
  /// begins on a Monday.
  int? get dayOfMoon => leapWeek ? null : day % 28 + 1;

  /// The English weekday name, `Thursday`.
  String get weekdayName => emtWeekdayNames[weekday];

  /// All the display labels of this instant's day.
  EmtLabels get labels => emtLabels(weekYear, day);

  /// This instant's date written out in English (SPEC section 3a), e.g.
  /// `the 11th Thursday of Q4 2026`; see [EmtWordsStyle] for the other forms.
  String words([EmtWordsStyle style = EmtWordsStyle.quarter]) =>
      emtWords(weekYear, day, style);

  /// The start (00:00 UTC) of the day named by a date in words, the strict inverse of
  /// [words]; see [emtParseWords].
  static EmtInstant parseWords(String s) {
    final r = emtParseWords(s);
    return EmtInstant.fromWeekYearDay(r.weekYear, r.day);
  }

  /// The start (00:00 UTC) of the next [n]th [isoWeekday] of a quarter strictly after
  /// this instant; see [emtNextQuarterly].
  EmtInstant nextQuarterly(int n, int isoWeekday) =>
      emtNextQuarterly(this, n, isoWeekday);

  /// Whether the instant's week-year has 371 days.
  bool get longYear => _yearLength(weekYear) == 371;

  /// The thousandths of the day elapsed, 0-999, truncated.
  int get millidays => nsOfDay ~/ (emtNanosPerDay ~/ 1000);

  // ----- formatting (fractions are TRUNCATED, never rounded) -----

  String _stamp(String sep, int precision, {bool withYear = true}) {
    _checkPrecision(precision, 0);
    final b = StringBuffer();
    if (withYear) b.write(_yearText(weekYear));
    b
      ..write(sep)
      ..write(day.toString().padLeft(3, '0'));
    if (precision > 0) {
      b
        ..write('.')
        ..write(_fracDigits(nsOfDay, emtNanosPerDay, precision));
    }
    return b.toString();
  }

  /// `2026@346.53412`. Precision 0 gives the date alone; the maximum is 18.
  String stamp([int precision = 5]) => _stamp('@', precision);

  /// `2026@346`.
  String date() => _stamp('@', 0);

  /// `2026emt346.53412`: the only fallback where `@` is not allowed.
  String restricted([int precision = 5]) => _stamp('emt', precision);

  /// `2026%40346.53412`, for a URL path or query. Never place a stamp directly after
  /// `//`: `http://2026@046.534/` is user 2026 at host 38.0.2.22.
  String url([int precision = 5]) => _stamp('%40', precision);

  /// `@346.534`: **display only** (the year is implied). Never stored or parsed.
  String short([int precision = 3]) => _stamp('@', precision, withYear: false);

  /// The time alone: `534emt` for precision 3, `534.12emt` for precision 5.
  String time([int precision = 3]) {
    _checkPrecision(precision, 3);
    final d = _fracDigits(nsOfDay, emtNanosPerDay, precision);
    return '${d.substring(0, 3)}${precision > 3 ? '.${d.substring(3)}' : ''}emt';
  }

  /// `.534`: clock faces only.
  String clock([int precision = 3]) {
    _checkPrecision(precision, 1);
    return '.${_fracDigits(nsOfDay, emtNanosPerDay, precision)}';
  }

  /// The labelled Modified Julian Date, `mjd61384.53412`, truncated toward minus infinity.
  String mjd([int precision = 5]) {
    _checkPrecision(precision, 0);
    // With M the whole MJD day and F the truncated fraction digits the value is M + 0.F.
    // For negative M that is written -(|M| - 0.F), which needs a borrow when F is not zero.
    var m = mjdDay;
    var frac = _fracDigits(nsOfDay, emtNanosPerDay, precision);
    var sign = '';
    if (m < 0) {
      sign = '-';
      m = -m;
      final last = frac.lastIndexOf(RegExp('[1-9]'));
      if (last >= 0) {
        m -= 1;
        // frac = 10^precision - frac, digit by digit (ten's complement).
        final codes = frac.codeUnits.toList();
        codes[last] = 0x30 + 10 - (codes[last] - 0x30);
        for (var k = 0; k < last; k++) {
          codes[k] = 0x30 + 9 - (codes[k] - 0x30);
        }
        frac = String.fromCharCodes(codes);
      }
    }
    return 'mjd$sign$m${precision > 0 ? '.$frac' : ''}';
  }

  /// The spoken English form of the time of day, e.g. `five thirty-four E M T`.
  String spoken() => emtSpoken(millidays);

  /// The stamp with the default 5 fraction digits.
  @override
  String toString() => stamp();

  /// For `jsonEncode`: the stamp with all 18 fraction digits, which carries the instant
  /// exactly ([parse] restores it).
  String toJson() => stamp(emtMaxPrecision);

  // ----- arithmetic -----

  /// The instant [ns] nanoseconds later (earlier if negative).
  EmtInstant addNanoseconds(BigInt ns) =>
      EmtInstant.fromUnixNanoseconds(unixNanoseconds + ns);

  /// The instant a Dart [Duration] later. Exact (a Duration counts microseconds).
  EmtInstant add(Duration duration) =>
      addNanoseconds(emtDurationToNanoseconds(duration));

  /// The instant [days] days later (earlier if negative), at the same time of day.
  EmtInstant addDays(int days) {
    if (days.abs() > _maxUnixDay - _minUnixDay)
      throw RangeError.value(days, 'days');
    return EmtInstant.fromUnixDay(unixDay + days, nsOfDay);
  }

  /// The same day number and time of day [years] week-years on. A leap-week day
  /// (364-370) that lands in a short year becomes day 363, or throws an
  /// [EmtRangeException] when [clamp] is false.
  EmtInstant plusYears(int years, {bool clamp = true}) {
    final r = _plusYears(weekYear, day, years, clamp);
    return EmtInstant.fromWeekYearDay(r.weekYear, r.day, nsOfDay);
  }

  /// `this - other` in nanoseconds (negative if [other] is later).
  BigInt difference(EmtInstant other) =>
      unixNanoseconds - other.unixNanoseconds;

  /// The instant at which this day began (fraction `.000`).
  EmtInstant get startOfDay => EmtInstant._(unixDay, 0);

  @override
  int compareTo(EmtInstant other) => unixDay != other.unixDay
      ? unixDay.compareTo(other.unixDay)
      : nsOfDay.compareTo(other.nsOfDay);

  bool operator <(EmtInstant other) => compareTo(other) < 0;
  bool operator >(EmtInstant other) => compareTo(other) > 0;
  bool operator <=(EmtInstant other) => compareTo(other) <= 0;
  bool operator >=(EmtInstant other) => compareTo(other) >= 0;

  @override
  bool operator ==(Object other) =>
      other is EmtInstant &&
      other.unixDay == unixDay &&
      other.nsOfDay == nsOfDay;

  @override
  int get hashCode => Object.hash(unixDay, nsOfDay);
}

/// Parses a time alone (`534emt`, `534.12emt`, or the prose form `534 EMT`) into
/// nanoseconds since the start of the day (the earliest nanosecond inside the named
/// interval). A time alone is not an instant: it has no date.
int emtParseTime(String s) {
  final m = _fullMatch(_timeRe, s);
  if (m == null)
    throw EmtFormatException('not an Earth Metric Time time of day', s);
  final digits = m[1]! + (m[2] ?? '');
  return _earliest(BigInt.parse(digits), BigInt.from(10).pow(digits.length))
      .toInt();
}

/// Whether [s] is a valid stamp or date in the `@` form (`2026@346.534`).
///
/// Text that only has the shape of a stamp but names no real day (`2025@364`,
/// `2026@999`) returns false, so a classifier that must also keep those away from
/// e-mail handling should test the shape itself as well.
///
/// A stamp has the shape of an e-mail address and of `user@host`, and e-mail validators
/// accept it. Check this first wherever text is classified as an address, a host or a
/// mention, and never auto-link a stamp (SPEC section 4).
bool emtIsStamp(String s) => s.contains('@') && EmtInstant.tryParse(s) != null;

// ---------- durations ----------

/// The length of one day in nanoseconds (SPEC section 3b), `d`.
const int emtDay = emtNanosPerDay;

/// One deciday, `dd` (everyday name "deci"): 8 640 000 000 000 ns = 2 h 24 min.
const int emtDeciday = emtNanosPerDay ~/ 10;

/// One centiday, `cd` (everyday name "centi"): 864 000 000 000 ns = 14 min 24 s.
const int emtCentiday = emtNanosPerDay ~/ 100;

/// One milliday, `md` (everyday name "milli"): 86 400 000 000 ns = 86.4 s.
const int emtMilliday = emtNanosPerDay ~/ 1000;

/// One microday, `ud` (everyday name "micro"): 86 400 000 ns = 0.0864 s.
const int emtMicroday = emtNanosPerDay ~/ 1000000;

/// The units of duration (SPEC section 3b), largest first.
enum EmtDurationUnit {
  /// Days, `d`.
  days(1, 'd', 'day', 'days', 'day', 'days'),

  /// Decidays (2 h 24 min), `dd`; everyday name "deci".
  decidays(10, 'dd', 'deciday', 'decidays', 'deci', 'deci'),

  /// Centidays (14 min 24 s), `cd`; everyday name "centi".
  centidays(100, 'cd', 'centiday', 'centidays', 'centi', 'centi'),

  /// Millidays (86.4 s), `md`; everyday name "milli".
  millidays(1000, 'md', 'milliday', 'millidays', 'milli', 'milli'),

  /// Microdays (86.4 ms), `ud`; everyday name "micro". `µd` is read but never written.
  microdays(1000000, 'ud', 'microday', 'microdays', 'micro', 'micro');

  final int _perDay;

  /// The symbol written after the number, `cd`.
  final String suffix;
  final String _formalOne, _formalMany, _shortOne, _shortMany;
  const EmtDurationUnit(this._perDay, this.suffix, this._formalOne,
      this._formalMany, this._shortOne, this._shortMany);

  /// The length of one unit in nanoseconds (exact; at most 8.64e13, so web-safe).
  int get nanoseconds => emtNanosPerDay ~/ _perDay;

  /// The length of one unit as a Dart [Duration] (exact: every unit is a whole number
  /// of microseconds).
  Duration get duration => Duration(microseconds: nanoseconds ~/ 1000);

  /// The unit with this symbol (`d`, `dd`, `cd`, `md`, `ud` or `µd`), or null.
  static EmtDurationUnit? fromSymbol(String symbol) => symbol == 'µd'
      ? microdays
      : values.where((u) => u.suffix == symbol).firstOrNull;
}

/// How a duration is written in words (SPEC section 3b).
enum EmtDurationStyle {
  /// The everyday form: `day`/`days`, and `deci`, `centi`, `milli`, `micro` with no
  /// plural: "2 centi".
  short,

  /// The formal form: "2 centidays", "1 deciday".
  formal,
}

/// A Dart [Duration] (microseconds) as nanoseconds.
BigInt emtDurationToNanoseconds(Duration d) =>
    BigInt.from(d.inMicroseconds) * BigInt.from(1000);

/// Writes a duration of [nanoseconds] as decimal days (`0.062d`), decidays, centidays
/// (`2.08cd`), millidays (`62.5md`) or microdays (`62500ud`) with [precision] fraction digits (0-18), truncated toward zero.
String emtFormatDuration(BigInt nanoseconds,
    {EmtDurationUnit unit = EmtDurationUnit.days, int precision = 3}) {
  _checkPrecision(precision, 0);
  final pow = BigInt.from(10).pow(precision);
  final units =
      nanoseconds.abs() * BigInt.from(unit._perDay) * pow ~/ _nsPerDay;
  final sign = nanoseconds.isNegative && units != BigInt.zero ? '-' : '';
  final frac = precision > 0
      ? '.${(units % pow).toString().padLeft(precision, '0')}'
      : '';
  return '$sign${units ~/ pow}$frac${unit.suffix}';
}

/// Parses a duration written in decimal days (`0.0625d`), decidays (`1dd`), centidays
/// (`2cd`), millidays (`62.5md`) or microdays (`10ud`, also `10µd`) into signed nanoseconds. The magnitude is the smallest
/// one inside the interval the digits name (else truncated toward zero), so a formatted
/// duration parses back to a value that formats identically, and 14 fraction digits of
/// a day carry a nanosecond duration exactly.
/// Strict: an optional `-`, digits with no leading zeros beyond a single `0`, an
/// optional `.` with 1 to 18 digits, then the unit; no white space.
BigInt emtParseDuration(String s) {
  final m = _fullMatch(_durationRe, s);
  if (m == null)
    throw EmtFormatException('not an Earth Metric Time duration', s);
  final n = m[2]!, f = m[3] ?? '', unit = m[4]!;
  if (n.length > 1 && n.startsWith('0'))
    throw EmtFormatException('non-canonical duration', s);
  final perDay = EmtDurationUnit.fromSymbol(unit)!._perDay;
  // The same rule as for instants, applied to the magnitude: the smallest whole
  // nanosecond inside the interval the digits name, else the floor of its start.
  final ns = _earliest(
      BigInt.parse(n + f), BigInt.from(perDay) * BigInt.from(10).pow(f.length));
  return m[1]!.isEmpty ? ns : -ns;
}

/// A duration in words (SPEC section 3b): the number exactly as [emtFormatDuration]
/// writes it (truncated toward zero, [precision] decimals), a space, then the unit's
/// name — "2 centi" ([EmtDurationStyle.short], the default) or "2 centidays"
/// ([EmtDurationStyle.formal]). The singular is used only when the number is exactly
/// `1` or `-1` ("1.0 days"). With no [unit], the largest unit of which the duration holds
/// at least one whole is chosen (30 minutes is "2 centi"), microdays below that.
String emtDurationWords(BigInt nanoseconds,
    {EmtDurationUnit? unit,
    EmtDurationStyle style = EmtDurationStyle.short,
    int precision = 0}) {
  final u = unit ??
      EmtDurationUnit.values.firstWhere(
          (u) => nanoseconds.abs() >= BigInt.from(u.nanoseconds),
          orElse: () => EmtDurationUnit.microdays);
  final text = emtFormatDuration(nanoseconds, unit: u, precision: precision);
  final number = text.substring(0, text.length - u.suffix.length);
  final one = number == '1' || number == '-1';
  final name = style == EmtDurationStyle.short
      ? (one ? u._shortOne : u._shortMany)
      : (one ? u._formalOne : u._formalMany);
  return '$number $name';
}

final RegExp _durationWordsRe =
    RegExp(r'^(-?[0-9]+(?:\.[0-9]{1,18})?) ([a-z]+)$');

/// Strictly reads a duration in words written by [emtDurationWords] in either style
/// ("2 centi", "1 deciday", "0.5 days") into signed nanoseconds, by the same rule as
/// [emtParseDuration]. Lower case and single spaces only; a singular name only with the
/// number `1` or `-1`, a plural name never with them. Otherwise throws an
/// [EmtFormatException].
BigInt emtParseDurationWords(String s) {
  final m = _fullMatch(_durationWordsRe, s);
  if (m != null) {
    final number = m[1]!, word = m[2]!;
    final one = number == '1' || number == '-1';
    for (final u in EmtDurationUnit.values) {
      final isOne = word == u._formalOne || word == u._shortOne;
      final isMany = word == u._formalMany || word == u._shortMany;
      if (!isOne && !isMany) continue;
      // Short names other than "day" have one form for every number.
      if (isOne && !isMany && !one)
        throw EmtFormatException('singular unit name needs the number 1', s);
      if (isMany && !isOne && one)
        throw EmtFormatException('plural unit name with the number 1', s);
      return emtParseDuration('$number${u.suffix}');
    }
  }
  throw EmtFormatException('not an Earth Metric Time duration in words', s);
}

// ---------- spoken ----------

const List<String> _ones = [
  'zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight',
  'nine', 'ten', 'eleven', 'twelve',
  'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen',
  'nineteen' //
];
const List<String> _tens = [
  '',
  '',
  'twenty',
  'thirty',
  'forty',
  'fifty',
  'sixty',
  'seventy',
  'eighty',
  'ninety'
];

/// The spoken English form of a three-digit time, 0-999 millidays: 534 is
/// `five thirty-four E M T`. The first digit is said as a word, then the last two digits
/// as a number; a final `00` is "hundred", `0n` is "oh n"; the suffix is always said.
String emtSpoken(int millidays) {
  RangeError.checkValueInInterval(millidays, 0, 999, 'millidays');
  final h = millidays ~/ 100, r = millidays % 100;
  final String tail;
  if (r == 0) {
    tail = 'hundred';
  } else if (r < 10) {
    tail = 'oh ${_ones[r]}';
  } else if (r < 20) {
    tail = _ones[r];
  } else {
    tail = _tens[r ~/ 10] + (r % 10 != 0 ? '-${_ones[r % 10]}' : '');
  }
  return '${_ones[h]} $tail E M T';
}

// ---------- dates in words (SPEC section 3a, English) ----------

/// The English weekday names, index 0 = Monday.
const List<String> emtWeekdayNames = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday',
  'Sunday' //
];

/// The casual season names of the quarters, index 0 = Q1. Names for quarters, not
/// astronomical seasons; northern hemisphere. "Autumn" is also read for Q4.
const List<String> emtSeasonNames = ['Winter', 'Spring', 'Summer', 'Fall'];

/// The 1-based display labels of a day (SPEC section 3a). [quarterNumber] and
/// [weekOfQuarter], [moon] and [dayOfMoon] are null in the leap week.
typedef EmtLabels = ({
  int isoWeek,
  int isoWeekday,
  int? quarterNumber,
  int? weekOfQuarter,
  int? moon,
  int? dayOfMoon,
  String weekdayName,
  bool leapWeek,
});

/// The ways of writing a date in words. Examples are for `2026@346`.
enum EmtWordsStyle {
  /// `2026 day 346`.
  day,

  /// `the 11th Thursday of Q4 2026`; in the leap week `leap Thursday 2026`.
  quarter,

  /// `the 11th Thursday of Fall 2026`; in the leap week `leap Thursday 2026`.
  season,

  /// `the 50th Thursday of 2026` (N is the ISO week).
  year,

  /// `Thursday of week 50, 2026`.
  week,

  /// The display line `Thursday · week 50 · Q4`; in the leap week `Thursday · leap week`.
  display,

  /// `moon 13, day 11, 2026` for `2026@346`; in the leap week `leap Thursday 2026`.
  moon,
}

/// An English ordinal: 1st, 2nd, 3rd, 4th, 11th, 12th, 13th, 21st, ...
String emtOrdinal(int n) {
  final String suffix;
  if (n % 100 >= 10 && n % 100 <= 20) {
    suffix = 'th';
  } else {
    suffix = switch (n % 10) { 1 => 'st', 2 => 'nd', 3 => 'rd', _ => 'th' };
  }
  return '$n$suffix';
}

/// The 1-based display labels for [day] (from 0) of [weekYear]. Throws a [RangeError]
/// if the day does not exist in that week-year.
EmtLabels emtLabels(int weekYear, int day) {
  _checkWeekYear(weekYear);
  RangeError.checkValueInInterval(day, 0, _yearLength(weekYear) - 1, 'day');
  final leap = day >= 364;
  return (
    isoWeek: day ~/ 7 + 1,
    isoWeekday: day % 7 + 1,
    quarterNumber: leap ? null : day ~/ 91 + 1,
    weekOfQuarter: leap ? null : (day % 91) ~/ 7 + 1,
    moon: leap ? null : day ~/ 28 + 1,
    dayOfMoon: leap ? null : day % 28 + 1,
    weekdayName: emtWeekdayNames[day % 7],
    leapWeek: leap,
  );
}

/// [day] (from 0) of [weekYear] written out in English, with exactly the reference
/// wording of SPEC section 3a. Throws a [RangeError] if the day does not exist.
String emtWords(int weekYear, int day,
    [EmtWordsStyle style = EmtWordsStyle.quarter]) {
  final l = emtLabels(weekYear, day);
  final wd = l.weekdayName, y = _yearText(weekYear);
  switch (style) {
    case EmtWordsStyle.day:
      return '$y day ${day.toString().padLeft(3, '0')}';
    case EmtWordsStyle.display:
      return l.leapWeek
          ? '$wd · leap week'
          : '$wd · week ${l.isoWeek} · Q${l.quarterNumber}';
    case EmtWordsStyle.quarter || EmtWordsStyle.season || EmtWordsStyle.moon
        when l.leapWeek:
      return 'leap $wd $y';
    case EmtWordsStyle.quarter:
      return 'the ${emtOrdinal(l.weekOfQuarter!)} $wd of Q${l.quarterNumber} $y';
    case EmtWordsStyle.season:
      return 'the ${emtOrdinal(l.weekOfQuarter!)} $wd of '
          '${emtSeasonNames[l.quarterNumber! - 1]} $y';
    case EmtWordsStyle.year:
      return 'the ${emtOrdinal(l.isoWeek)} $wd of $y';
    case EmtWordsStyle.week:
      return '$wd of week ${l.isoWeek}, $y';
    case EmtWordsStyle.moon:
      return 'moon ${l.moon}, day ${l.dayOfMoon}, $y';
  }
}

const String _wYear = r'(-?[0-9]{4,})';
final String _wWeekday = '(${emtWeekdayNames.join('|')})';
const String _wOrd = r'([1-9][0-9]?)(st|nd|rd|th)';
final RegExp _wDayRe = RegExp('^$_wYear day ([0-9]{3})\$');
final RegExp _wQuarterRe =
    RegExp('^the $_wOrd $_wWeekday of Q([1-4]) $_wYear\$');
final RegExp _wSeasonRe = RegExp(
    '^the $_wOrd $_wWeekday of (Winter|Spring|Summer|Fall|Autumn) $_wYear\$');
final RegExp _wYearRe = RegExp('^the $_wOrd $_wWeekday of $_wYear\$');
final RegExp _wWeekRe = RegExp('^$_wWeekday of week ([1-9][0-9]?), $_wYear\$');
final RegExp _wLeapRe = RegExp('^leap $_wWeekday $_wYear\$');
final RegExp _wMoonRe =
    RegExp('^moon ([1-9][0-9]?), day ([1-9][0-9]?), $_wYear\$');

int _wordsYear(String y, String s) {
  final digits = y.startsWith('-') ? y.substring(1) : y;
  if ((digits.length > 4 && digits.startsWith('0')) ||
      (y.startsWith('-') && BigInt.parse(digits) == BigInt.zero)) {
    throw EmtFormatException('non-canonical year', s);
  }
  if (digits.length > 9)
    throw EmtFormatException('week-year out of range', s, outOfRange: true);
  return int.parse(y);
}

/// Strictly reads a date written by [emtWords] in any style except `display`, and
/// returns its week-year and day number (from 0). Casing, single spaces and the correct
/// ordinal suffix are required; "Autumn" is accepted as well as "Fall". Anything else,
/// or a day that does not exist in that week-year, throws an [EmtFormatException].
({int weekYear, int day}) emtParseWords(String s) {
  int weekYear, day;
  int weekdayIndex(String name) => emtWeekdayNames.indexOf(name);
  int ordinalValue(String digits, String suffix) {
    final n = int.parse(digits);
    if (emtOrdinal(n) != '$digits$suffix')
      throw EmtFormatException('wrong ordinal suffix', s);
    return n;
  }

  RegExpMatch? m;
  if ((m = _fullMatch(_wDayRe, s)) != null) {
    weekYear = _wordsYear(m![1]!, s);
    day = int.parse(m[2]!);
  } else if ((m = _fullMatch(_wQuarterRe, s)) != null ||
      (m = _fullMatch(_wSeasonRe, s)) != null) {
    final n = ordinalValue(m![1]!, m[2]!);
    final q = int.tryParse(m[4]!) ??
        ((m[4] == 'Autumn' ? 4 : emtSeasonNames.indexOf(m[4]!) + 1));
    weekYear = _wordsYear(m[5]!, s);
    if (n > 13) throw EmtFormatException('a quarter has 13 weeks', s);
    day = (q - 1) * 91 + (n - 1) * 7 + weekdayIndex(m[3]!);
  } else if ((m = _fullMatch(_wYearRe, s)) != null) {
    final n = ordinalValue(m![1]!, m[2]!);
    weekYear = _wordsYear(m[4]!, s);
    day = (n - 1) * 7 + weekdayIndex(m[3]!);
  } else if ((m = _fullMatch(_wWeekRe, s)) != null) {
    weekYear = _wordsYear(m![3]!, s);
    day = (int.parse(m[2]!) - 1) * 7 + weekdayIndex(m[1]!);
  } else if ((m = _fullMatch(_wMoonRe, s)) != null) {
    final moon = int.parse(m![1]!), dayOfMoon = int.parse(m[2]!);
    if (moon > 13 || dayOfMoon > 28)
      throw EmtFormatException('a year has 13 moons of 28 days', s);
    weekYear = _wordsYear(m[3]!, s);
    day = (moon - 1) * 28 + dayOfMoon - 1;
  } else if ((m = _fullMatch(_wLeapRe, s)) != null) {
    weekYear = _wordsYear(m![2]!, s);
    day = 364 + weekdayIndex(m[1]!);
  } else {
    throw EmtFormatException('not an Earth Metric Time date in words', s);
  }
  if (day >= _yearLength(weekYear)) {
    throw EmtFormatException('no day $day in week-year $weekYear', s,
        outOfRange: true);
  }
  return (weekYear: weekYear, day: day);
}

// ---------- recurrences ----------

void _checkIsoWeekday(int isoWeekday) =>
    RangeError.checkValueInInterval(isoWeekday, 1, 7, 'isoWeekday');

/// The day number (from 0) of the [n]th [isoWeekday] (1 = Monday) of quarter
/// [quarterNumber] (1-4) of [weekYear]. [n] is 1-13, or -1 to -13 counting from the end
/// (-1 is the last, which is the 13th). Every quarter has exactly 13 of each weekday, so
/// the answer does not depend on the week-year. Throws a [RangeError] for arguments out
/// of range.
int emtNthWeekdayOfQuarter(
    int weekYear, int quarterNumber, int n, int isoWeekday) {
  _checkWeekYear(weekYear);
  RangeError.checkValueInInterval(quarterNumber, 1, 4, 'quarterNumber');
  _checkIsoWeekday(isoWeekday);
  if (n == 0 || n < -13 || n > 13)
    throw RangeError.value(n, 'n', 'must be 1 to 13 or -1 to -13');
  final week = n > 0 ? n - 1 : 13 + n;
  return (quarterNumber - 1) * 91 + week * 7 + isoWeekday - 1;
}

/// The day number (from 0) of the [n]th [isoWeekday] (1 = Monday) of [weekYear]. [n] is
/// 1 to 52 (53 in a long year), or negative counting from the end. The nth weekday of
/// the year is in ISO week n. Throws a [RangeError] for arguments out of range.
int emtNthWeekdayOfYear(int weekYear, int n, int isoWeekday) {
  _checkWeekYear(weekYear);
  _checkIsoWeekday(isoWeekday);
  final weeks = _yearLength(weekYear) ~/ 7;
  if (n == 0 || n < -weeks || n > weeks)
    throw RangeError.value(n, 'n', 'must be 1 to $weeks or -1 to -$weeks');
  final week = n > 0 ? n - 1 : weeks + n;
  return week * 7 + isoWeekday - 1;
}

/// The start (00:00 UTC) of the next [n]th [isoWeekday] of a quarter strictly after
/// [after], e.g. "every third Monday of the quarter" is `emtNextQuarterly(t, 3, 1)`.
/// Throws a [RangeError] for arguments out of range or past the last representable day.
EmtInstant emtNextQuarterly(EmtInstant after, int n, int isoWeekday) {
  final y = after.weekYear;
  for (final yy in [y, y + 1]) {
    for (var q = 1; q <= 4; q++) {
      final t = EmtInstant.fromWeekYearDay(
          yy, emtNthWeekdayOfQuarter(yy, q, n, isoWeekday));
      if (t > after) return t;
    }
  }
  throw StateError('unreachable');
}
