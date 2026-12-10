/// Earth Metric Time (https://earthmetrictime.com): one decimal clock and one calendar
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
/// ```
///
/// The year of an EMT date is the ISO 8601 week-numbering year, **not** the Gregorian
/// year: 1 January 2027 is `2026@368`. The accessor is therefore [EmtInstant.weekYear]
/// and nothing here is called plain `year`. Days, weeks, weekdays and quarters count
/// from 0.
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
const int nanosPerDay = 86400000000000;

/// The Modified Julian Date of 1970-01-01.
const int mjdUnixEpoch = 40587;

/// The largest number of fraction digits that can be formatted or parsed.
const int maxPrecision = 18;

/// The supported range of week-years.
const int minWeekYear = -999999999;
const int maxWeekYear = 999999999;

final BigInt _nsPerDay = BigInt.from(nanosPerDay);

/// Thrown for a string that is not strictly valid, or names a day that does not exist.
class EmtFormatException extends FormatException {
  /// True when the string is well formed but the value is out of range (for example
  /// `2025@364`: 2025 is a short year).
  final bool outOfRange;
  const EmtFormatException(super.message, super.source,
      {this.outOfRange = false});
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

final int _minUnixDay = _yearStart(minWeekYear);
final int _maxUnixDay = _yearStart(maxWeekYear + 1) - 1;

void _checkWeekYear(int weekYear) {
  if (weekYear < minWeekYear || weekYear > maxWeekYear) {
    throw RangeError.range(weekYear, minWeekYear, maxWeekYear, 'weekYear');
  }
}

/// The Unix day (days since 1970-01-01) of day 0 of a week-year: the Monday of the week
/// containing 4 January of that Gregorian year.
int yearStart(int weekYear) {
  _checkWeekYear(weekYear);
  return _yearStart(weekYear);
}

/// The number of days in a week-year: 364, or 371 in a long year.
int yearLength(int weekYear) {
  _checkWeekYear(weekYear);
  return _yearLength(weekYear);
}

/// Whether a week-year has a leap week (371 days). 71 years in every 400 are long.
bool isLongYear(int weekYear) => yearLength(weekYear) == 371;

/// The same day number [years] week-years on. A leap-week day (364-370) that lands in a
/// short year becomes day 363 when [clamp] is true (the default) and throws a
/// [RangeError] when it is false.
({int weekYear, int day, bool clamped}) plusYears(
        int weekYear, int day, int years,
        {bool clamp = true}) =>
    _plusYears(weekYear, day, years, clamp);

({int weekYear, int day, bool clamped}) _plusYears(
    int weekYear, int day, int years, bool clamp) {
  _checkWeekYear(weekYear);
  RangeError.checkValueInInterval(day, 0, _yearLength(weekYear) - 1, 'day');
  if (years.abs() > 2 * maxWeekYear) throw RangeError.value(years, 'years');
  final y = weekYear + years;
  _checkWeekYear(y);
  if (day >= _yearLength(y)) {
    if (!clamp)
      throw RangeError('no such day in target week-year: $y has no day $day');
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
  if (precision < min || precision > maxPrecision) {
    throw RangeError.range(precision, min, maxPrecision, 'precision');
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
    RegExp(r'^(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|md|ud|µd)$');

// Dart's `$` can match before a final line terminator only in multi-line mode, which
// is not used here; the explicit check below keeps that true on every platform.
RegExpMatch? _fullMatch(RegExp re, String s) {
  final m = re.firstMatch(s);
  return (m != null && m.start == 0 && m.end == s.length) ? m : null;
}

/// A point on the POSIX time scale with nanosecond resolution, read as Earth Metric
/// Time. Immutable; equal instants are `==` and have the same hash code.
class EmtInstant implements Comparable<EmtInstant> {
  /// The day number counted from 1970-01-01 (negative before it).
  final int unixDay;

  /// Nanoseconds since the day began at 00:00 UTC, `0 <= nsOfDay < nanosPerDay`.
  final int nsOfDay;

  const EmtInstant._(this.unixDay, this.nsOfDay);

  /// 1970-01-01T00:00:00Z, which is `1970@003.000`.
  static const EmtInstant unixEpoch = EmtInstant._(0, 0);

  /// The earliest and latest representable instants.
  static final EmtInstant min = EmtInstant._(_minUnixDay, 0);
  static final EmtInstant max = EmtInstant._(_maxUnixDay, nanosPerDay - 1);

  /// From a Unix day number and the nanoseconds elapsed in that day.
  factory EmtInstant.fromUnixDay(int unixDay, [int nsOfDay = 0]) {
    if (unixDay < _minUnixDay || unixDay > _maxUnixDay) {
      throw RangeError.range(unixDay, _minUnixDay, _maxUnixDay, 'unixDay');
    }
    RangeError.checkValueInInterval(nsOfDay, 0, nanosPerDay - 1, 'nsOfDay');
    return EmtInstant._(unixDay, nsOfDay);
  }

  /// From EMT fields. [day] counts from 0 and must exist in the week-year.
  factory EmtInstant.fromWeekYearDay(int weekYear, int day, [int nsOfDay = 0]) {
    _checkWeekYear(weekYear);
    RangeError.checkValueInInterval(day, 0, _yearLength(weekYear) - 1, 'day');
    return EmtInstant.fromUnixDay(_yearStart(weekYear) + day, nsOfDay);
  }

  /// From nanoseconds since the Unix epoch. A [BigInt] because an `int` cannot hold
  /// them on the web (see the library documentation).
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
          BigInt.from(mjdUnixEpoch) * _nsPerDay;
      try {
        return EmtInstant.fromUnixNanoseconds(ns);
      } on RangeError {
        throw EmtFormatException('day count out of range', s, outOfRange: true);
      }
    }
    throw EmtFormatException('not an Earth Metric Time string', s);
  }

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
  int get mjdDay => unixDay + mjdUnixEpoch;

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

  /// Whether the instant's week-year has 371 days.
  bool get longYear => _yearLength(weekYear) == 371;

  /// The thousandths of the day elapsed, 0-999, truncated.
  int get millidays => nsOfDay ~/ (nanosPerDay ~/ 1000);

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
        ..write(_fracDigits(nsOfDay, nanosPerDay, precision));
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
    final d = _fracDigits(nsOfDay, nanosPerDay, precision);
    return '${d.substring(0, 3)}${precision > 3 ? '.${d.substring(3)}' : ''}emt';
  }

  /// `.534`: clock faces only.
  String clock([int precision = 3]) {
    _checkPrecision(precision, 1);
    return '.${_fracDigits(nsOfDay, nanosPerDay, precision)}';
  }

  /// The labelled Modified Julian Date, `mjd61384.53412`, truncated toward minus infinity.
  String mjd([int precision = 5]) {
    _checkPrecision(precision, 0);
    // With M the whole MJD day and F the truncated fraction digits the value is M + 0.F.
    // For negative M that is written -(|M| - 0.F), which needs a borrow when F is not zero.
    var m = mjdDay;
    var frac = _fracDigits(nsOfDay, nanosPerDay, precision);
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
  String toJson() => stamp(maxPrecision);

  // ----- arithmetic -----

  /// The instant [ns] nanoseconds later (earlier if negative).
  EmtInstant addNanoseconds(BigInt ns) =>
      EmtInstant.fromUnixNanoseconds(unixNanoseconds + ns);

  /// The instant a Dart [Duration] later. Exact (a Duration counts microseconds).
  EmtInstant add(Duration duration) =>
      addNanoseconds(durationToNanoseconds(duration));

  /// The instant [days] days later (earlier if negative), at the same time of day.
  EmtInstant addDays(int days) {
    if (days.abs() > _maxUnixDay - _minUnixDay)
      throw RangeError.value(days, 'days');
    return EmtInstant.fromUnixDay(unixDay + days, nsOfDay);
  }

  /// The same day number and time of day [years] week-years on. A leap-week day
  /// (364-370) that lands in a short year becomes day 363, or throws a [RangeError]
  /// when [clamp] is false.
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
int parseTime(String s) {
  final m = _fullMatch(_timeRe, s);
  if (m == null)
    throw EmtFormatException('not an Earth Metric Time time of day', s);
  final digits = m[1]! + (m[2] ?? '');
  return _earliest(BigInt.parse(digits), BigInt.from(10).pow(digits.length))
      .toInt();
}

/// Whether [s] is a valid stamp or date in the `@` form (`2026@346.534`).
///
/// A stamp has the shape of an e-mail address and of `user@host`, and e-mail validators
/// accept it. Check this first wherever text is classified as an address, a host or a
/// mention, and never auto-link a stamp (SPEC section 4).
bool isStamp(String s) => s.contains('@') && EmtInstant.tryParse(s) != null;

// ---------- durations ----------

/// Units for writing durations. Decidays and centidays are always written as words.
enum DurationUnit {
  /// Days, `d`.
  days(1, 'd'),

  /// Millidays (86.4 s), `md`.
  millidays(1000, 'md'),

  /// Microdays (86.4 ms), `ud`. The micro sign is never written.
  microdays(1000000, 'ud');

  final int _perDay;
  final String suffix;
  const DurationUnit(this._perDay, this.suffix);
}

/// A Dart [Duration] (microseconds) as nanoseconds.
BigInt durationToNanoseconds(Duration d) =>
    BigInt.from(d.inMicroseconds) * BigInt.from(1000);

/// Writes a duration of [nanoseconds] as decimal days (`0.062d`), millidays (`62.5md`)
/// or microdays (`62500ud`) with [precision] fraction digits (0-18), truncated toward zero.
String formatDuration(BigInt nanoseconds,
    {DurationUnit unit = DurationUnit.days, int precision = 3}) {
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

/// Parses a duration written in decimal days (`0.0625d`), millidays (`62.5md`) or
/// microdays (`10ud`, also `10µd`) into signed nanoseconds. The magnitude is the smallest
/// one inside the interval the digits name (else truncated toward zero), so a formatted
/// duration parses back to a value that formats identically, and 14 fraction digits of
/// a day carry a nanosecond duration exactly.
/// Strict: an optional `-`, digits with no leading zeros beyond a single `0`, an
/// optional `.` with 1 to 18 digits, then the unit; no white space.
BigInt parseDuration(String s) {
  final m = _fullMatch(_durationRe, s);
  if (m == null)
    throw EmtFormatException('not an Earth Metric Time duration', s);
  final n = m[2]!, f = m[3] ?? '', unit = m[4]!;
  if (n.length > 1 && n.startsWith('0'))
    throw EmtFormatException('non-canonical duration', s);
  final perDay = unit == 'd' ? 1 : (unit == 'md' ? 1000 : 1000000);
  // The same rule as for instants, applied to the magnitude: the smallest whole
  // nanosecond inside the interval the digits name, else the floor of its start.
  final ns = _earliest(
      BigInt.parse(n + f), BigInt.from(perDay) * BigInt.from(10).pow(f.length));
  return m[1]!.isEmpty ? ns : -ns;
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
