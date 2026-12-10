# Status — Flutter package (`libs/flutter`)

Everything below was run with Flutter 3.44.0 (Dart 3.12.0) in the community
`ghcr.io/cirruslabs/flutter:stable` image on Linux x86-64, **headless, with `flutter test`**.

> **Nothing here has been seen on a device or in a browser.** Widget tests render with Flutter's
> test font, in which every glyph is a solid block, so they establish layout, colours, timing and
> semantics but say nothing about how the digits look in a real font. Sizes are the shared design's
> first values and need tuning on a screen.

## Verified

| What | How | Result |
|---|---|---|
| Analysis | `flutter analyze` (flutter_lints) | no issues |
| Widget tests | `flutter test` | 11 tests, all passing |
| Reading, stamp, calendar line | same run | `.534` with the point in the accent colour at 0.15 × the digit size; `2026@346.534`; `Thursday · week 49 · quarter 3`; leap week wording; dark appearance colours. |
| Ticking | same run, with fake timers and an injected clock | the third digit does not change 43.1 s into a half-elapsed milliday and does change 0.2 s later; five consecutive millidays; rollover to the next day; at five digits a change every 0.864 s; the timer is cancelled on disposal. |
| Tap to switch 3 ↔ 5 digits | same run | extra digits half-size and secondary; callback receives 5 then 3. |
| Semantics | same run | one node labelled "five thirty-four E M T, 2026 at day 346, Thursday" with a tap action; digits, label and line are not separate nodes; a stamp is not a link and is read as a date. The label's spoken part equals all 1000 `spoken` vectors. |
| Reduced motion | same run | no animated switcher; no frame scheduled after a change. |
| Core through the path dependency | same run | clock-face and stamp strings for all 6576 vector instants. |
| Golden images | `flutter test --update-goldens` once, then `flutter test` three more times, the last in a fresh container | `test/goldens/face_light.png` and `face_dark_five_digits.png` are stable in this image. They pin layout and colours in the test font. |

## Not verified

- Any real device, emulator, browser, or desktop window; real fonts; text scaling; right-to-left
  locales; screen readers themselves (TalkBack, VoiceOver).
- Golden images on any other Flutter version or host: they may differ by a pixel elsewhere.
- Flutter versions other than 3.44.0. `pubspec.yaml` says `flutter: ">=3.19.0"` as an estimate; the
  code uses `Color.withValues`, which older versions lack.
- Widgets for the home screen (Android app widgets, iOS WidgetKit) are not part of this package;
  they belong to the native apps.
- There is no runnable example project, only `example/lib/main.dart`, which the tests build.

## Departures from the brief

- The brief asked for a "day ring"; `apps/apple/DESIGN.md` specifies a day **line**, and this follows
  the design document.
- The digit change is a 0.6 s cross-fade, not the numeric roll the Apple apps get from the system.

## Licence

The owner has not chosen a licence: `publish_to: none`, no LICENSE file.
