import 'package:earthmetrictime/earthmetrictime.dart';

/// Text for user interfaces. Everything here is display text; machine-readable forms
/// are the methods of [EmtInstant] itself (`stamp`, `restricted`, `url`, ...).
///
/// Week and quarter numbers here are the 1-based display labels of SPEC section 3a
/// (`isoWeek`, `quarterNumber`), never the 0-based arithmetic fields.
abstract final class EmtFormatter {
  /// The English name of the weekday, `Thursday`.
  static String weekdayName(EmtInstant t) => t.weekdayName;

  /// The three-letter English weekday, `Thu`.
  static String weekdayShort(EmtInstant t) => t.weekdayName.substring(0, 3);

  /// The clock-face reading, `.534` or `.53412`. For display only.
  static String face(EmtInstant t, [int precision = 3]) => t.clock(precision);

  /// The digits of the reading without the point: `534`, or `53412` at precision 5.
  static String digits(EmtInstant t, [int precision = 3]) => t.clock(precision).substring(1);

  /// The calendar line under the stamp, the specification's display line:
  /// `Thursday · week 50 · Q4`, or `Friday · leap week` in the leap week.
  static String calendarLine(EmtInstant t) => t.words(EmtWordsStyle.display);

  /// The compact calendar line for small surfaces: `Thu · W50 · Q4` (`Fri · W53 · leap`).
  static String calendarLineShort(EmtInstant t) =>
      '${weekdayShort(t)} · W${t.isoWeek} · ${t.leapWeek ? 'leap' : 'Q${t.quarterNumber}'}';

  /// The date in words (SPEC section 3a): `the 11th Thursday of Q4 2026` by default, or
  /// `leap Friday 2026` in the leap week. Other styles: see [EmtWordsStyle].
  static String words(EmtInstant t, [EmtWordsStyle style = EmtWordsStyle.quarter]) => t.words(style);

  /// What a screen reader should say for the face: the spoken time, the day number,
  /// then the date in words, e.g.
  /// `five thirty-four E M T, 2026 day 346, the 11th Thursday of Q4 2026`.
  static String semanticsLabel(EmtInstant t) => '${t.spoken()}, ${t.weekYear} day ${t.day}, ${t.words()}';

  /// How long until the reading at [precision] digits next changes: the time to the
  /// next multiple of 10^-precision day. Never zero.
  static Duration untilNextChange(EmtInstant t, int precision) {
    RangeError.checkValueInInterval(precision, 1, 9, 'precision');
    var step = emtNanosPerDay;
    for (var k = 0; k < precision; k++) {
      step ~/= 10;
    }
    final remaining = step - t.nsOfDay % step;
    // Round up to the microsecond so that a timer never fires before the change.
    return Duration(microseconds: (remaining + 999) ~/ 1000);
  }
}
