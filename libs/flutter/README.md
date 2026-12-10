# earthmetrictime_flutter — Earth Metric Time widgets for Flutter

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This package draws
the clock face — the `.534` reading with its point, over the day line — and stamps, on top of the
pure-Dart [`earthmetrictime`](../dart) package, which it re-exports.

## Install

```yaml
dependencies:
  earthmetrictime_flutter:
    path: .../libs/flutter      # not yet published
```

## Example

```dart
import 'package:earthmetrictime_flutter/earthmetrictime_flutter.dart';

const EmtClock()                          // the whole face; keeps itself up to date
EmtStampText(EmtInstant.now())            // 2026@346.534, monospaced, never a link
Text(EmtFormatter.calendarLine(t))        // "Thursday · week 49 · quarter 3"
EmtDayLine.at(t, colors: EmtColors.light) // the day line on its own
```

## What is in it

| Piece | What it does |
|---|---|
| `EmtClock` | Label, reading, day line, stamp and calendar line, left-aligned, never wider than 560. A timer fires exactly when the reading changes: every milliday (86.4 s) at three digits, every 0.864 s at five. Tapping the reading switches between three digits and five (`toggleOnTap`, `onPrecisionChanged`). Inject `now:` in tests. |
| `EmtReading` | The point (a disc in the accent colour, 0.15 × the digit size, seated on the baseline) and the digits in light weight with tabular figures; the 4th and 5th digits half-size and secondary. |
| `EmtDayLine` | The day as a line: elapsed part in the accent colour, the rest a quiet track, the point riding above the present moment, nine deciday ticks below. Decorative, excluded from semantics. |
| `EmtStampText` | A stamp, monospaced and verbatim. |
| `EmtFormatter` | `face`, `digits`, `calendarLine`, `calendarLineShort`, `weekdayName`, `semanticsLabel`, `untilNextChange`. |
| `EmtColors`, `EmtMetrics` | The colours (light and dark) and proportions of the shared design in `apps/apple/DESIGN.md`, so the widget matches the native apps. |

**The design is a point and a line, not a ring.** The shared design document describes the day as a
horizontal line with the point riding above it, so that is what `EmtDayLine` draws.

**Accessibility.** The face is one semantics node. Its label is the spoken form from the
specification, then the date: "five thirty-four E M T, 2026 at day 346, Thursday". It is not a live
region (a clock must not interrupt a screen reader every 86 seconds). With the platform's
reduce-motion setting the digits change without animation. A stamp is read as a date, not spelled
out like an address.

**`weekYear` is not the Gregorian year.** 1 January 2027 is `2026@368`; the calendar line then reads
`Friday · week 52 · leap week`. Use `t.weekYear`, never a year copied from a `DateTime`.

**A stamp is not an e-mail address.** `2026@346.534` has the shape of `user@host`. `EmtStampText`
draws plain text with no gesture recogniser; do not pass stamps through linkifying widgets, and in
URLs use `t.url(3)`.

See [STATUS.md](STATUS.md) for exactly what has been tested.
