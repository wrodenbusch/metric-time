import 'package:earthmetrictime/earthmetrictime.dart';

/// Text for user interfaces. Everything here is display text; machine-readable forms
/// are the methods of [EmtInstant] itself (`stamp`, `restricted`, `url`, ...).
abstract final class EmtFormatter {
  static const List<String> _weekdays = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday' //
  ];

  /// The English name of the weekday (`weekday` 0 is Monday).
  static String weekdayName(EmtInstant t) => _weekdays[t.weekday];

  /// The three-letter English weekday, `Thu`.
  static String weekdayShort(EmtInstant t) => _weekdays[t.weekday].substring(0, 3);

  /// The clock-face reading, `.534` or `.53412`. For display only.
  static String face(EmtInstant t, [int precision = 3]) => t.clock(precision);

  /// The digits of the reading without the point: `534`, or `53412` at precision 5.
  static String digits(EmtInstant t, [int precision = 3]) => t.clock(precision).substring(1);

  /// The calendar line under the stamp: `Thursday · week 49 · quarter 3`. Weeks and
  /// quarters count from 0, as the specification does; in the leap week the last part
  /// reads `leap week`.
  static String calendarLine(EmtInstant t) =>
      '${weekdayName(t)} · week ${t.week} · ${t.leapWeek ? 'leap week' : 'quarter ${t.quarter}'}';

  /// The compact calendar line for small surfaces: `Thu · W49 · Q3` (`Thu · W52 · leap`).
  static String calendarLineShort(EmtInstant t) =>
      '${weekdayShort(t)} · W${t.week} · ${t.leapWeek ? 'leap' : 'Q${t.quarter}'}';

  /// What a screen reader should say for the face: the spoken time, then the date read
  /// digit group by digit group, e.g. `five thirty-four E M T, 2026 at day 346, Thursday`.
  static String semanticsLabel(EmtInstant t) =>
      '${t.spoken()}, ${t.weekYear} at day ${t.day}, ${weekdayName(t)}';

  /// How long until the reading at [precision] digits next changes: the time to the
  /// next multiple of 10^-precision day. Never zero.
  static Duration untilNextChange(EmtInstant t, int precision) {
    RangeError.checkValueInInterval(precision, 1, 9, 'precision');
    var step = nanosPerDay;
    for (var k = 0; k < precision; k++) {
      step ~/= 10;
    }
    final remaining = step - t.nsOfDay % step;
    // Round up to the microsecond so that a timer never fires before the change.
    return Duration(microseconds: (remaining + 999) ~/ 1000);
  }
}
