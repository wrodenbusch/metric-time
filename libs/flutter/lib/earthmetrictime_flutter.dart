/// Flutter widgets for Earth Metric Time (https://earthmetrictime.com).
///
/// ```dart
/// import 'package:earthmetrictime_flutter/earthmetrictime_flutter.dart';
///
/// const EmtClock()                       // the face: label, .534, day line, stamp, calendar line
/// EmtStampText(EmtInstant.now())         // 2026@346.534, monospaced, never auto-linked
/// EmtFormatter.calendarLine(t)           // "Thursday · week 50 · Q4"
/// EmtFormatter.words(t)                  // "the 11th Thursday of Q4 2026"
/// ```
///
/// The pure-Dart core (`EmtInstant` and friends) is re-exported.
library;

export 'package:earthmetrictime/earthmetrictime.dart';

export 'src/clock.dart';
export 'src/formatter.dart';
export 'src/theme.dart';
