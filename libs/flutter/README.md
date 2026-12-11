# earthmetrictime_flutter — Earth Metric Time widgets for Flutter

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This package draws
the clock face — the `.534` reading with its point, over the day line — and stamps, on top of the
pure-Dart [`earthmetrictime`](https://pub.dev/packages/earthmetrictime) package, which it
re-exports.

## Install

Not yet published on pub.dev. Once it (and the `earthmetrictime` core it depends on) is, this will
work:

```sh
flutter pub add earthmetrictime_flutter
```

## Example

```dart
import 'package:earthmetrictime_flutter/earthmetrictime_flutter.dart';

final t = EmtInstant.now();
const EmtClock()                          // the whole face; keeps itself up to date
EmtStampText(t)                           // 2026@346.534, monospaced, never a link
Text(EmtFormatter.calendarLine(t))        // "Thursday · week 50 · Q4"
Text(EmtFormatter.words(t))               // "the 11th Thursday of Q4 2026"
EmtDayLine.at(t)                          // the day line on its own
```

## What is in it

| Piece | What it does |
|---|---|
| `EmtClock` | Label, reading, day line, stamp, calendar line (`Thursday · week 50 · Q4`) and the date in words (`the 11th Thursday of Q4 2026`), left-aligned, never wider than 560 (and exactly 560 inside a parent of unbounded width, such as a `Row`). Refreshes when the app returns to the foreground. A timer fires exactly when the reading changes: every milliday (86.4 s) at three digits, every 10 micro (0.864 s) at five. Tapping the reading switches between three digits and five (`toggleOnTap`, `onPrecisionChanged`). Inject `now:` in tests. |
| `EmtReading` | The point (a disc in the accent colour, 0.15 × the digit size, seated on the baseline) and the digits in light weight with tabular figures; the 4th and 5th digits half-size and secondary. |
| `EmtDayLine` | The day as a line: elapsed part in the accent colour, the rest a quiet track, the point riding above the present moment, nine deciday ticks below. Decorative, excluded from semantics. |
| `EmtStampText` | A stamp, monospaced and verbatim. |
| `EmtFormatter` | `face`, `digits`, `calendarLine`, `calendarLineShort` (`Thu · W50 · Q4`), `words`, `weekdayName`, `semanticsLabel`, `untilNextChange`. |
| `EmtColors`, `EmtTheme`, `EmtMetrics` | The colours (light and dark) and proportions of the shared design, so the widget matches the native apps. Colours come from the widget's own argument, else the nearest `EmtTheme` (wrap your app in `EmtTheme(colors: EmtColors.dark, …)` if its theme does not follow the platform brightness), else the platform brightness. |

**The design is a point and a line, not a ring.** The shared design document describes the day as a
horizontal line with the point riding above it, so that is what `EmtDayLine` draws.

**Weeks and quarters are shown counted from 1.** Day numbers count from 0 (they measure days
elapsed), but week and quarter numbers are labels: `2026@346` is week 50 of the ISO calendar and in
Q4. The leap week (days 364–370) belongs to no quarter and is shown as `Friday · leap week` and
`leap Friday 2026`.

**Right-to-left locales.** The reading, the stamp and the day line stay left to right under Arabic
or Hebrew: numbers and stamps have one written form everywhere.

**English only.** The label `EARTH METRIC TIME`, weekday names, the calendar line, the date in words
and the screen-reader hints are English in this version.

**Accessibility.** The face is one semantics node. Its label is the spoken form from the
specification, then the date: "five thirty-four E M T, 2026 day 346, the 11th Thursday of Q4 2026". It is not a live
region (a clock must not interrupt a screen reader every 86 seconds). With the platform's
reduce-motion setting the digits change without animation. A stamp is read as a date, not spelled
out like an address.

**`weekYear` is not the Gregorian year.** 1 January 2027 is `2026@368`; the calendar line then reads
`Friday · leap week`. Use `t.weekYear`, never a year copied from a `DateTime`.

**A stamp is not an e-mail address.** `2026@346.534` has the shape of `user@host`. `EmtStampText`
draws plain text with no gesture recogniser; do not pass stamps through linkifying widgets, and in
URLs use `t.url(3)`.

A runnable example is in [`example/`](example/lib/main.dart).

## Licence

MIT OR Apache-2.0, at your option; see [LICENSE](LICENSE).

See [STATUS.md](STATUS.md) for exactly what has been tested.
