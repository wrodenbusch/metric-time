# Building the Apple apps on a Mac

**Update, 10 December 2026:** all of steps 1–4 now run on GitHub's hosted Mac
(`.github/workflows/apple.yml`, Xcode 16.4); everything builds, and UI tests and screenshots
run in the simulators. Settled there: checklist items 1, 2, 5 (label updates; panel opens),
6–14, 16, 17, 18, 19, 22 and 23. Item 10 needed no split. Still open, needing a device:
3, 4, 15, 20, 21, plus the widget-placement, VoiceOver, StandBy and Set Clock checks in
section 5. See `STATUS.md`.

Requirements: macOS 14 or later, Xcode 16 or later (the package uses Swift tools 6.0),
Homebrew. Step 1 starts at the repository root and returns to it; step 2 changes into
`apps/apple`, and steps 2–4 are all run from there, in one shell session (steps 3 and 4 share
the `IOS_SIM` and `WATCH_SIM` variables).

## 0. Tools

```sh
xcodebuild -version                      # expect Xcode 16.0 or later
brew install xcodegen
xcodegen --version                       # expect 2.40 or later
```

## 1. Test the package natively first

This is the part that is known to work on Linux; it should work unchanged on a Mac, and it
is the quickest signal that the toolchain is sound.

```sh
cd libs/swift
swift build 2>&1 | tail -3
swift test 2>&1 | grep -E "EMT-|Executed|error"
cd ../../apps/apple/EMTKit && swift test 2>&1 | grep -E "EMT-|Executed|error"   # 39 tests
cd ../../..
```

Expected: the library's last `Executed` line reads `Executed 54 tests, with 0 failures`, and there are
eighteen `EMT-VECTORS` lines (the thirteen draft-5 sections plus words, words_bad,
recur_quarter, recur_year and next_quarterly), the first of
which reads `instants: 6576 rows passed field-for-field, 0 skipped`. If the count differs,
the specification has moved on since this was written: trust the vectors, not this number.

One test (`testWithoutPrivilegesTheSystemRefusesAndTheClockDoesNotMove`) runs
`/bin/date -u <time>` **without** privileges and asserts that macOS refuses. It skips itself
if run as root. Do not run the test suite with `sudo`.

## 2. Generate the Xcode project

```sh
cd apps/apple
xcodegen generate                        # writes EarthMetricTime.xcodeproj and Generated/*.plist
xcodebuild -list -project EarthMetricTime.xcodeproj
```

Expected schemes: `EMTPhone`, `EMTWatch`, `EMTMac` (and targets `EMTWidgets`, `EMTWatchWidgets`,
`EMTMacWidgets`).

## 3. Build each platform for its simulator

Both simulator platforms must be installed (the iPhone scheme also builds the embedded
watch app), and the commands below pick a simulator that exists on this machine:

```sh
xcodebuild -downloadPlatform iOS        # no-ops if already installed
xcodebuild -downloadPlatform watchOS

# the identifier (UDID) of the first available iPhone and Apple Watch simulators
IOS_SIM=$(xcrun simctl list devices available | grep -m1 'iPhone' | grep -oE '[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}')
WATCH_SIM=$(xcrun simctl list devices available | grep -m1 'Apple Watch' | grep -oE '[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}')
echo "iPhone: $IOS_SIM   Watch: $WATCH_SIM"   # both must be non-empty
```

```sh
# iPhone app + its widget extension + the embedded watch app
xcodebuild -project EarthMetricTime.xcodeproj -scheme EMTPhone \
  -destination "platform=iOS Simulator,id=$IOS_SIM" \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build 2>&1 | tail -30

# Watch app + complications on their own
xcodebuild -project EarthMetricTime.xcodeproj -scheme EMTWatch \
  -destination "platform=watchOS Simulator,id=$WATCH_SIM" \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build 2>&1 | tail -30

# Mac menu-bar app + its widget extension (project.yml signs both ad hoc so the widget's sandbox entitlement applies)
xcodebuild -project EarthMetricTime.xcodeproj -scheme EMTMac \
  -destination 'platform=macOS' \
  -derivedDataPath build build 2>&1 | tail -30
```

Each should end with `** BUILD SUCCEEDED **`.

If the iPhone build fails only because of the embedded watch app, remove the line
`- target: EMTWatch` from the `EMTPhone` target in `project.yml`, regenerate, and build the two
separately; then come back to the embedding (checklist item 1).

To see every distinct error rather than the last thirty lines, run the same command with a
different filter in place of `| tail -30`:

```sh
xcodebuild -project EarthMetricTime.xcodeproj -scheme EMTPhone \
  -destination "platform=iOS Simulator,id=$IOS_SIM" \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build 2>&1 | grep "error:" | sort -u
```

## 4. Run and capture screenshots

```sh
mkdir -p screenshots

# iPhone
xcrun simctl boot "$IOS_SIM" ; open -a Simulator
xcrun simctl install "$IOS_SIM" build/Build/Products/Debug-iphonesimulator/EMTPhone.app
xcrun simctl launch "$IOS_SIM" org.earthmetrictime.app
sleep 3 && xcrun simctl io "$IOS_SIM" screenshot screenshots/ios-clock-light.png
xcrun simctl ui "$IOS_SIM" appearance dark
sleep 1 && xcrun simctl io "$IOS_SIM" screenshot screenshots/ios-clock-dark.png
# largest Dynamic Type size
xcrun simctl ui "$IOS_SIM" content_size accessibility-extra-extra-extra-large
sleep 1 && xcrun simctl io "$IOS_SIM" screenshot screenshots/ios-clock-ax5.png
xcrun simctl ui "$IOS_SIM" content_size large

# Watch
xcrun simctl boot "$WATCH_SIM"
xcrun simctl install "$WATCH_SIM" build/Build/Products/Debug-watchsimulator/EMTWatch.app
xcrun simctl launch "$WATCH_SIM" org.earthmetrictime.app.watchkitapp
sleep 3 && xcrun simctl io "$WATCH_SIM" screenshot screenshots/watch-clock.png

# Mac (the reading appears in the menu bar; click it for the panel)
open build/Build/Products/Debug/EMTMac.app
screencapture -x screenshots/mac-menubar.png
```

Widgets cannot be placed from the command line. In the simulator, long-press the Home
Screen → Edit → Add Widget → EMT, and add each size; lock the device (`Device → Lock`) and
customise the Lock Screen to add the circular, rectangular and inline widgets; on the watch,
edit a face to add each complication and scroll up for the Smart Stack. Then take the same
`simctl io ... screenshot` captures. Screenshots wanted: small and medium on the Home Screen
in light and dark, the three Lock Screen widgets, each watch complication, the Smart
Stack card, the Mac panel, and the Mac "Set this Mac's clock" section **without pressing
Set Clock**. StandBy needs a real iPhone (locked, charging, on its side); the simulator has
no StandBy.

## 5. Things to check by eye, against DESIGN.md

- The point is a sun-coloured disc sitting on the baseline in front of the digits.
- The digits do not shift sideways when they change (tabular figures).
- At the largest Dynamic Type size nothing is clipped; the face scrolls if it must.
- VoiceOver reads the face as "five thirty-four E M T. Thursday, day 346 of 2026, …", and
  reads a stamp from its spoken form rather than character by character.
- No stamp anywhere is underlined or tappable as a link or e-mail address.
- Leave a Home Screen widget alone for ten minutes: the digits must advance every 86.4 s
  and the day line must creep. Compare with the app. Then see checklist item 3.
- In the Mac panel, open "Set this Mac's clock…" on the smallest display you have: the
  Cancel and Set Clock buttons must be on screen (the panel cannot scroll).
- Put a widget on a Mac desktop and click a window so the widget fades; check StandBy at
  night on an iPhone. The digits must stay legible (`Ink` in `Widgets/WidgetViews.swift`).

## 6. Do NOT do this casually

`Set this Mac's clock…` in the Mac panel really sets the system clock (after macOS asks for
an administrator password). Test it only on a machine where that is acceptable, with
"Set time and date automatically" switched back on afterwards. Everything short of pressing
`Set Clock…` — typing a stamp, reading the previewed command — is harmless. The command
itself is unit-tested as a string (`ClockSettingTests`), and pressing Cancel at the password
prompt should produce "Cancelled. The clock was not changed."

---

## Checklist: where this is most likely to be wrong

Ordered by how likely each is to stop the build, most likely first. "Fallback" is what to do
if the first attempt does not compile.

1. **Embedding the watch app in the iPhone app (`project.yml`, `EMTPhone` → `- target: EMTWatch`).**
   XcodeGen should add an "Embed Watch Content" phase for a watchOS `application` dependency.
   If it does not, or validation complains about bundle identifiers, the watch app's id
   (`org.earthmetrictime.app.watchkitapp`) must stay prefixed by the iPhone app's id and
   `WKCompanionAppBundleIdentifier` must equal `org.earthmetrictime.app`. Fallback: drop the
   dependency and ship the watch app as watch-only (add `WKWatchOnly: true`, remove
   `WKCompanionAppBundleIdentifier`).
2. **`Shared/TickSchedule.swift` — the custom `TimelineSchedule`.** I am confident of the
   protocol's shape (`func entries(from:mode:) -> Entries` with `Entries: Sequence` of
   `Date`) but have not compiled the conformance; `Entries` is inferred as `EMTTickSequence`.
   If inference fails add `typealias Entries = EMTTickSequence`. Fallback:
   `TimelineView(.periodic(from: .now, by: 0.864))` and compute the reading from
   `context.date` (it re-renders more often but shows the same thing).
3. **Widget timelines with one entry per 86.4 s (`EMTWidgetTimelinePlanner.standard`).**
   This compiles; the question is behaviour. Apple's "Keeping a widget up to date" says
   entries should be "at least about 5 minutes apart", and the `Timeline` documentation
   that "WidgetKit may not update the widget's view exactly at a timeline entry's date".
   Against that, Apple's own Smart Stack sample builds one-minute entries, and per-minute
   clock widgets are common. Watch a real device for an hour: if the system skips or
   coalesces entries so that the digits lag, switch `WidgetFamilies.clockPlanner` to `.calm` (two digits, one
   entry per 14.4 min, inside the guidance) and report it in `STATUS.md`.
4. **`ProgressView(timerInterval:countsDown:label:currentValueLabel:)` in widgets
   (`Widgets/WidgetViews.swift`, `WidgetDayLine` and `CircularWidget`).** The initializer
   exists (iOS 16, watchOS 9, macOS 13). Uncertain: (a) whether `EmptyView` in both closures
   hides all text as intended; (b) whether `.progressViewStyle(.circular)` draws a filling
   ring in `accessoryCircular` — reports say it does in widgets, while inside an app the
   same view is an indeterminate spinner; (c) Apple-forum reports of the bar sticking at
   100 % on the dimmed Always-On Lock Screen (iOS 16.2). Fallback for the ring:
   `Gauge(value: entry.reading.dayFractionForDrawing) { EmptyView() }
   .gaugeStyle(.accessoryCircularCapacity)` — static per entry, which is accurate to 0.1 %
   while the widget is on its milliday rung; hide it when `fractionDigits < 2`.
5. **`MenuBarExtra` (`Mac/EMTMenuBarApp.swift`).** `MenuBarExtra { content } label: { }`
   with `.menuBarExtraStyle(.window)`, macOS 13+. Uncertain: whether the label re-renders
   when `clock.reading` changes (it should: `clock` is a `@StateObject` read in the scene
   body) and whether `.accessibilityLabel` on a label `Text` is honoured. Also check the
   panel's behaviour when the administrator prompt appears: the panel is expected to close,
   which is why the outcome is stored on `MenuClock` and shown the next time it opens.
6. **`MenuClock` and Swift concurrency.** It is `@MainActor`; the timer and notification
   closures are delivered on the main run loop and enter the actor with
   `MainActor.assumeIsolated { … }` (macOS 14). In Swift 5 mode this should produce at most
   warnings. `Task.detached { try? ClockSetRunner.run(…) }` returns an optional
   `Outcome`, which is `Sendable`.
7. **`#if os(...)` inside `switch` and modifier chains** (`Widgets/WidgetViews.swift`,
   `Shared/ConverterView.swift`). The widget view avoids `#if` inside a `switch` by having
   one whole `content` property per platform. The converter has `#if os(iOS)` in the middle
   of a modifier chain, which needs Swift 5.5+.
8. **Widget families per platform (`WidgetFamilies` in `Widgets/EMTWidgets.swift`).**
   `accessoryCorner` is watchOS-only; `systemSmall`/`systemMedium` are not available on
   watchOS; macOS is given only the system families. If a family is rejected, the list is
   the single place to change.
9. **`widgetLabel` on the corner complication** takes a `Text` here — the most conservative
   choice. Once it builds, try a `ProgressView(timerInterval:)` or `Gauge` in its place to
   get the day line curved along the bezel.
10. **The asset catalog (`Shared/Assets.xcassets`), generated by hand-written JSON.** One
    `AppIcon` set holds the iOS and watchOS single-size 1024 images and the macOS sizes. If
    `actool` objects, split it into three sets and point each target's
    `ASSETCATALOG_COMPILER_APPICON_NAME` at its own. Colour sets are plain sRGB with a dark
    variant.
11. **macOS widget extension sandbox.** macOS loads only sandboxed extensions, so
    `EMTMacWidgets` gets an entitlements file from `project.yml`. It needs at least ad-hoc
    signing, which `project.yml` sets (`CODE_SIGN_IDENTITY: "-"`); with `CODE_SIGNING_ALLOWED=NO` the widget will build
    but not appear in the gallery.
12. **`Info.plist` keys.** Generated by XcodeGen from `project.yml`: `UILaunchScreen: {}`
    for iOS, `WKApplication` for the watch app, `NSExtension` →
    `com.apple.widgetkit-extension` for each widget extension, `LSUIElement` for the Mac
    app. If an app launches to a black screen or an extension is "not a valid widget
    extension", look here first.
13. **The iPhone scheme also builds the watch app**, so the watchOS platform must be
    installed in Xcode (Settings → Components) or the iPhone build fails for that reason alone.
14. **Mixed `CGFloat`/`Double` arithmetic in `DayLine` (`Shared/ClockFace.swift`).** Made
    explicit after review; if the type checker still complains or is slow, split the
    expressions into `let`s.
15. **Size of the widget timeline.** The standard plan is about 350 entries (the calm one
    about 130). Widget extensions have roughly 30 MB of memory; confirm on a device that the
    timeline is accepted and the extension is not killed while building it. If it is, lower
    `preciseMillidays` in `EMTWidgetTimelinePlanner.standard` (and keep `reloadAfterMillidays`
    at about two thirds of it).
16. **"My Day" re-renders once a minute** (`iOS/MyDayScreen.swift`). Open a time picker and
    leave it open across a minute boundary: it must not be dismissed. If it is, move the
    `TimelineView` so it wraps only the day line and the sentence under it.
17. **Toggling three/five digits** (`iOS/ClockScreen.swift`): the `TimelineView` has
    `.id(digits)` so the new schedule starts at once; confirm the tick rate changes immediately.
18. **`#Preview` macros (`*Previews.swift`, six files).** Never checked by any compiler
    that expands macros. The widget form is `#Preview("Name", as: .systemSmall) { Widget() }
    timeline: { entry; entry }`. **If a previews file is what stops the build, delete that
    file and carry on** — nothing refers to them — and note it in `STATUS.md`.
19. **Editing "My Day" (`iOS/MyDayScreen.swift`).** A `TextField` and a `DatePicker` in each
    row, `.onDelete`, `EditButton`, `ToolbarItem(placement: .topBarLeading / .topBarTrailing)`
    (iOS 17). Check that typing a name does not lose focus on each keystroke (every edit
    rewrites the stored list); if it does, keep the name in local `@State` and save on submit.
20. **Widget ink with the background removed (`Ink` in `Widgets/WidgetViews.swift`).** When
    `showsWidgetContainerBackground` is false in full-colour mode the text is drawn white, on
    the assumption that the only such place is StandBy by day, which is black. Check StandBy
    on a real iPhone in light appearance; if the small widget is ever shown full-colour on a
    light backdrop without its background, this is the line to change.
21. **What counts as an "update" on the watch.** Apple says a widget-based complication
    "receives up to 75 updates per day". The watch plan assumes that means timeline reloads
    (it asks for about 13 a day) and not timeline entries (it has one per 86.4 s). Wear a
    watch with the circular complication for a few hours and compare with the app: if the
    digits stall, use `.calm` for `WidgetFamilies.clockPlanner` on watchOS.
22. **Height of the watch face (`Watch/EMTWatchApp.swift`, `WatchClockView`).** Reading at
    58 pt, day line, two text lines: about 150 pt. Check the smallest watch (40/41 mm); if
    the last line is clipped, drop the reading to 50 pt.
23. **Small API details I believe but could not compile:** `.onChange(of:) { _, new in }`
    (iOS 17 two-parameter form); `TextField(_:text:prompt:)`; `Text(date, format:)`;
    `.contentTransition(.numericText())`; `.containerBackground(for: .widget) { … }`;
    `AccessoryWidgetBackground()`; `.widgetAccentable()`; `Timer(fire:interval:repeats:block:)`;
    `Notification.Name.NSSystemClockDidChange`; `MainActor.assumeIsolated`;
    `ProcessInfo.beginActivity(options:reason:)`; `.background(_:in:)` with a shape;
    `@Environment(\.widgetRenderingMode)`; `@Environment(\.showsWidgetContainerBackground)`;
    `Capsule().fill(.tertiary)`.

## After it builds

- Raise the apps to Swift 6 mode (`SWIFT_VERSION: "6.0"` in `project.yml`) and fix what
  strict concurrency reports; the package already passes it.
- Open each `*Previews.swift` in Xcode and check the canvas; the widget previews step through
  every state of the ladder (three digits, two, one, date only, expired).
- Tune the sizes in DESIGN.md against real screens and write the tuned values back.
- Replace `UNTESTED` in `STATUS.md` with what was built, on which Xcode, and attach the screenshots.
