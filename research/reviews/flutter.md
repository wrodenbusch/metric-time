# Pre-release review: `libs/flutter` (`earthmetrictime_flutter` 0.1.0)

**Verdict: READY AFTER FIXES.** The code is correct and tidy; the package cannot be published as it stands (`publish --dry-run` fails with 2 errors), and the face mis-renders in right-to-left locales.

Reviewed 2026-12-10. Independent reviewer, read-only. All commands were run in a temp copy (`/tmp/flutrev.*`) inside `ghcr.io/cirruslabs/flutter:stable` (Flutter 3.44.0):

- `flutter analyze`: no issues.
- `flutter test`: 11/11 pass, matching STATUS.md.
- `flutter pub publish --dry-run` (with `publish_to: none` commented out in the copy): **2 errors and 2 warnings**, quoted under B1–B3.
- pub.dev lookup (`/api/packages/<name>` returns 404): `earthmetrictime_flutter` and `earthmetrictime` both look free.

## What is right

- **No EMT logic is reimplemented here.** The reading comes from `EmtInstant.clock()`, the stamp from `stamp()` and the spoken form from `spoken()`, all in `libs/dart`. So truncation is inherited from the core library, and the core is checked against all 6576 vector instants. The only arithmetic in this package is `EmtFormatter.untilNextChange` (`lib/src/formatter.dart:39-48`). It works in integer nanoseconds, the step is exact for precision 1–9, and it rounds up to the microsecond, so the timer never fires before the change. If it does fire early, the next schedule corrects it. The `double` fraction is used only for drawing the day line, which §4.5 allows.
- **Ticking.** One `Timer` is set for the exact next boundary at 10^-3 or 10^-5 day, cancelled in `dispose`, and guarded by `mounted`. There is no periodic timer, so it does not drift.
- **Semantics.** The face is one container node whose label is the spoken form, then the date and weekday. It is not a live region and offers a tap action with a hint. The stamp's semantics label avoids "2026 at 346 dot 534". There are no gesture recognisers on stamps (§4.1).
- Constructors are `const` and the colours are `@immutable`. Reduced motion is honoured.

## Blockers

**B1. Path dependency on the core package.** `pubspec.yaml:17-18`.
- Problem: `earthmetrictime: path: ../dart`. The dry run reports: *Don't depend on "earthmetrictime" from the path source* (plus the analyzer warning `invalid_dependency`).
- Fix:
  1. Publish `libs/dart` as `earthmetrictime` 0.1.0 first. Its `pubspec.yaml` also has `publish_to: none` and the same "no licence" comment, so the same fixes apply to it.
  2. Change this package's dependency to `earthmetrictime: ^0.1.0`.
  3. Keep local development working with an unpublished `libs/flutter/pubspec_overrides.yaml` containing `dependency_overrides: {earthmetrictime: {path: ../dart}}`. Add that file to `.gitignore`, or list it in a `.pubignore`.

**B2. Licence file is not recognised by pub.dev.** Package root.
- Problem: the files are `LICENSE-MIT` and `LICENSE-APACHE`. pub requires a file named exactly `LICENSE`. The dry run reports: *You must have a LICENSE file in the root directory.*
- Fix: add `LICENSE` containing a one-line dual-licence statement ("Licensed under either of Apache-2.0 or MIT at your option"), followed by both full texts. You can keep the two split files as well. Do the same in `libs/dart`.

**B3. `publish_to: none` and stale "do not publish" text.** `pubspec.yaml:7-8`.
- Problem: `# No licence has been chosen by the project owner yet; do not publish.` / `publish_to: none`. This is now false, and it blocks publishing.
- Fix: delete both lines, here and in `libs/dart/pubspec.yaml`.

## Should-fix

**S1. The face mis-renders in right-to-left locales.** `lib/src/clock.dart:67-100` (`EmtReading`'s `Row`) and the day line painter (`clock.dart:139-160`).
- Problem: `Row` lays its children out in the ambient `Directionality`. Under Arabic or Hebrew the reading becomes `534●` (point after the digits), and at 5 digits the half-size extras sit to the left of the main digits.
- Fix: wrap `EmtReading`'s `Row`, and the stamp text, in `Directionality(textDirection: TextDirection.ltr, ...)`. Numbers and stamps are LTR in every locale (SPEC §3 has one form for every locale).
- Decide whether the day line should run left to right too. The design says `.000` at the left, so pin it.
- Add a widget test that builds the face under `TextDirection.rtl` and asserts the point's x position is less than the digits'.

**S2. The face goes stale after the app is resumed or the clock is corrected.** `clock.dart:236-246`.
- Problem: the `Timer` runs on the monotonic clock. On iOS that clock does not advance while the device sleeps, and timers do not run while the app is backgrounded. After resume the face can show an old reading for up to a milliday (86.4 s), or for 0.864 s at five digits. The same happens if the wall clock is stepped by NTP or by the user.
- Fix: mix in `WidgetsBindingObserver` and call `_tick()` from `didChangeAppLifecycleState` when the state is `resumed`. `_tick` already reschedules.

**S3. Colours follow the platform brightness, not the app theme.** `clock.dart:29` (`EmtStampText`) and `clock.dart:255` (`EmtClock`).
- Problem: both use `MediaQuery.platformBrightnessOf`. An app that forces a dark theme while the OS is light gets dark-on-dark text. `EmtStampText` cannot take `EmtColors` at all, only a single `color`. No colours can be set app-wide.
- Fix: provide an inherited `EmtTheme` (an `InheritedWidget` holding `EmtColors`), and/or a `ThemeExtension<EmtColors>` for Material apps. Resolve colours in this order: explicit argument, then `EmtTheme`, then platform brightness. Also make `EmtReading.colors` optional (`clock.dart:54`) for consistency with the other widgets.

**S4. `EmtClock` throws inside unbounded-width parents.** `clock.dart:126-128`.
- Problem: `EmtDayLine` asks for `width: double.infinity`. The clock's `ConstrainedBox` only sets a `maxWidth`, so placing `EmtClock` in a `Row` (or anything that gives unbounded width) triggers a layout assertion.
- Fix: use a `LayoutBuilder` and fall back to a fixed width (e.g. `EmtMetrics.maxWidth`) when `maxWidth` is infinite. Alternatively, document the constraint in the dartdoc and README.

**S5. pub.dev package hygiene.**
- No `CHANGELOG.md`; the dry run warns about it. Add one with a `## 0.1.0` entry.
- `pubspec.yaml` has no `repository:` or `issue_tracker:` field. Add them; they count towards pub points.
- No runnable example (`example/` has no `pubspec.yaml`). pub.dev's example tab and pub points both want one. Add `example/pubspec.yaml` depending on `earthmetrictime_flutter: {path: ../}`.

**S6. README is not ready for publication.** `README.md:6, 10-14`.
- The Install section shows a `path:` dependency with "not yet published". Replace it with `flutter pub add earthmetrictime_flutter`.
- The link `[earthmetrictime](../dart)` is broken on pub.dev. Use `https://pub.dev/packages/earthmetrictime`.
- The example uses `t` without defining it. Add `final t = EmtInstant.now();`.
- There is no licence section. Add a line stating MIT OR Apache-2.0.

**S7. STATUS.md and the pubspec comment are stale.**
- `STATUS.md` "Licence" section (last lines) says "no LICENSE file" and `publish_to: none`. That is false now that the two licence files exist. Update it after B2/B3.
- `STATUS.md` correctly says there is no runnable example; update it if S5 is done.

## Nits

- `pubspec.yaml:11`: `sdk: ^3.0.0` while requiring `flutter: >=3.27.0`, which ships Dart 3.6. Set `sdk: ^3.6.0` so the constraint is honest. STATUS already says 3.27 was never tried, so nothing below 3.44 is tested; consider `>=3.27.0` only after a CI run on 3.27.
- `test/clock_test.dart:187` reads `../../vectors/vectors.json`, outside the package, and that test file ships in the archive. Harmless, since pub does not run tests, but a published copy's tests fail. Add a `.pubignore` with `test/`, or skip the test when the file is missing.
- `didUpdateWidget` (`clock.dart:222-228`) ignores a changed `now` callback. Call `_tick()` when `old.now != widget.now`.
- User-visible strings are English and not localisable: `'EARTH METRIC TIME'`, the weekday names, the tap hints `'show five digits'`, and the stamp label `' at day '`. That is acceptable for 0.1, but say so in the README, or take a label/strings parameter.
- `_monoFallback` (`clock.dart:10`) with `fontFamily: 'monospace'` is fine on Android. On iOS and macOS the system monospaced font is not reachable by the name `SF Mono`. Expect a proportional fallback there until it is checked on a device; STATUS already says no device has been tried.
- `EmtStampText` defaults to `precision = 3` while the core `stamp()` defaults to 5. That fits the SPEC display rule, but document the difference in the dartdoc.
- Arguably `untilNextChange` belongs in `libs/dart` (e.g. `EmtInstant.untilNextChange(precision)`), so that every UI port shares one implementation. Not a correctness issue.
- `analysis_options.yaml` disables `curly_braces_in_flow_control_structures`. Fine, but pub's score uses the default lints, not this file.

## Security

No findings. There is no I/O, network access, platform channel, or parsing of untrusted input in `lib/`. Stamps are rendered as plain `Text` with no recognisers, as §4.1 requires. The dry-run archive (25 KB) contains only sources, tests, goldens and docs: no secrets.
