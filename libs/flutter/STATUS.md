# Status — Flutter package (`libs/flutter`)

The Flutter widgets, built on the SPEC draft 7 core, show the 1-based labels — weeks and quarters counted from 1
(`Thursday · week 50 · Q4`) and the date in words (`the 11th Thursday of Q4 2026`) — and pass all
17 widget, golden and vector tests headless with Flutter 3.44.0; nothing has been seen on a device
or in a browser, and the package is not yet published (it can be once its `earthmetrictime`
dependency is on pub.dev).

Everything below was run with Flutter 3.44.0 (Dart 3.12.0) in the community
`ghcr.io/cirruslabs/flutter:stable` image on Linux x86-64, **headless, with `flutter test`**, against
the core package in `../dart` through `pubspec_overrides.yaml`.

> Widget tests render with Flutter's test font, in which every glyph is a solid block, so they
> establish layout, colours, timing and semantics but say nothing about how the digits look in a
> real font. Sizes are the shared design's first values and need tuning on a screen.

## Verified

| What | How | Result |
|---|---|---|
| Analysis | `flutter analyze` (flutter_lints), in the package and in `example/` | no issues |
| Widget tests | `flutter test` | **17 tests, all passing** (run three times, identical) |
| Reading, stamp, calendar line, words | same run | `.534` with the point in the accent colour at 0.15 × the digit size; `2026@346.534`; `Thursday · week 50 · Q4`; `the 11th Thursday of Q4 2026`; in the leap week `Friday · leap week` and `leap Friday 2026`; the calendar line and the words equal the `display` and `quarter` forms of all 377 `words` vectors. |
| Ticking | same run, with fake timers and an injected clock | the third digit does not change 43.1 s into a half-elapsed milliday and does change 0.2 s later; five consecutive millidays; rollover to the next day; at five digits a change every 0.864 s; the timer is cancelled on disposal. |
| Resume and a new clock source | same run | after a simulated suspend/resume the reading jumps to the current time without waiting for the timer; replacing the `now` callback is read at once. |
| Right-to-left | same run, under `TextDirection.rtl` | the point stays left of the digits, the extra digits right of them, and the stamp is laid out left to right. |
| Colours | same run | `EmtTheme(colors: EmtColors.dark)` under a light platform gives dark colours to the face, `EmtStampText` and `EmtReading`; an explicit `colors:` argument still wins. |
| Unbounded width | same run | `EmtClock` inside a `Row` lays out without an exception, with the day line 560 wide. |
| Tap to switch 3 ↔ 5 digits | same run | extra digits half-size and secondary; callback receives 5 then 3. |
| Semantics | same run | one node labelled "five thirty-four E M T, 2026 day 346, the 11th Thursday of Q4 2026" with a tap action; digits, label and line are not separate nodes; a stamp is not a link and is read as a date. The label's spoken part equals all 1000 `spoken` vectors. |
| Reduced motion | same run | no animated switcher; no frame scheduled after a change. |
| Core through the dependency | same run | clock-face and stamp strings for all 6576 vector instants. |
| Golden images | `flutter test --update-goldens` once, then `flutter test` twice | `test/goldens/face_light.png` and `face_dark_five_digits.png` (400 × 340, now with the words line) are stable in this image. They pin layout and colours in the test font. |
| Packaging | `flutter pub publish --dry-run` | **0 warnings, 1 hint**: the hint is that the core dependency is overridden by `pubspec_overrides.yaml` for local development (that file is not in the archive). Without the override the dry run stops at "could not find package earthmetrictime at https://pub.dev", as expected until the core is published. The archive (15 KB) holds `lib/`, `example/` (with its own `pubspec.yaml`), README, CHANGELOG, STATUS and the licence files; `test/` is left out by `.pubignore` because it reads the vectors from outside the package. |

## Not verified

- Any real device, emulator, browser, or desktop window; real fonts; text scaling; screen readers
  themselves (TalkBack, VoiceOver). On iOS and macOS the system monospaced font may not be found by
  the names in the fallback list, so stamps may render proportionally there.
- Resolving against the published `earthmetrictime` package (it does not exist yet).
- Golden images on any other Flutter version or host: they may differ by a pixel elsewhere.
- Flutter versions other than 3.44.0. `pubspec.yaml` says `flutter: ">=3.27.0"` (and Dart `^3.6.0`,
  which 3.27 ships) because the code uses `Color.withValues`; 3.27 itself was not tried.
- `flutter run` of the example: it has a `pubspec.yaml` and analyzes clean, and the tests build its
  widget, but no platform folders were generated and it was never launched.
- Widgets for the home screen (Android app widgets, iOS WidgetKit) are not part of this package;
  they belong to the native apps.

## Departures from the brief

- The brief asked for a "day ring"; the shared design specifies a day **line**, and this follows the
  design.
- The digit change is a 0.6 s cross-fade, not the numeric roll the Apple apps get from the system.

## Licence

MIT OR Apache-2.0, at the user's option. `LICENSE` carries the dual-licence statement and both full
texts (pub requires a file of that exact name); `LICENSE-MIT` and `LICENSE-APACHE` are the same texts
on their own.

## Before publishing (owner)

1. Publish `libs/dart` as `earthmetrictime` 0.1.0 first (`dart pub publish` there).
2. Then `flutter pub publish` here. The dependency is already `earthmetrictime: ^0.1.0`;
   `pubspec_overrides.yaml` stays in the repository for local development and is not uploaded.
