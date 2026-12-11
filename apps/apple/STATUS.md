# Status — apps/apple

The iPhone, Apple Watch and Mac apps and their widgets compile, and the three apps run in Apple's simulators and on a hosted Mac; nothing has yet run on a real iPhone or Apple Watch. On GitHub's hosted Mac runner (macOS 15.8.3, Xcode 16.4, Swift 6.1.2) the Swift library passes its 54 tests natively (specification draft 6), the apps' `EMTKit` package passes 39 on Linux; the iPhone app with its widget extension and embedded watch app builds for the iOS 18.5 simulator, the watch app with its complications for watchOS 11.5, and the Mac menu-bar app with its widgets for macOS. The iPhone app (iPhone 16 Pro simulator), the watch app (Series 10, 46 mm and 42 mm) and the Mac menu-bar app have been launched and screenshotted, and UI tests confirm that the iPhone and watch faces show the same reading as one computed independently from the simulator's clock, and that they advance on their own. Widgets placed on a real Home Screen, Lock Screen, watch face or StandBy, their refresh budget, and actually setting the Mac's clock still need a physical device.

The CI workflow is `.github/workflows/apple.yml`; push to the `ci-apple` branch to run it.

## What exists

| Piece | Files | State |
|---|---|---|
| iPhone/iPad app: clock, converter both ways, "My Day", explainer | `iOS/`, `Shared/` | compiles; runs in the iPhone simulator; every tab screenshotted in light and dark |
| Widget extension: Home Screen small and medium, Lock Screen circular/rectangular/inline, StandBy (uses small), Mac desktop | `Widgets/` | compiles for iOS and macOS; layouts drawn to PNG outside WidgetKit (`screenshots/widget-*.png`); never placed on a Home Screen |
| Apple Watch app, complications (circular, corner, inline, rectangular), Smart Stack (rectangular) | `Watch/`, `Widgets/` | compiles; app runs in the watch simulator; complications never placed on a face |
| Mac menu-bar app with converter panel and "Set this Mac's clock" | `Mac/` | compiles; launches and shows the reading in the menu bar; the clock-setting action has never been run |
| XcodeGen project | `project.yml` | generates with XcodeGen 2.49; the iPhone scheme embeds the watch app |
| Colour assets and app icons | `Shared/Assets.xcassets`, `tools/make_assets.py` | accepted by Xcode's asset compiler for all three platforms; the watch app ignores the catalog's colours (see below) |
| `#Preview` blocks for every view and every widget family | `*Previews.swift` in each directory | compile (they are part of every Debug build); never opened in Xcode's canvas |
| Design description | `DESIGN.md` | checked against the simulator screenshots; not on a device |

## Draft 6 (run 48648483445, 10 December 2026, all steps green)

https://github.com/wrodenbusch/metric-time/actions/runs/48648483445

- Every display now uses the 1-based labels of SPEC §3a: `Thursday · week 50 · Q4` on the
  face, `Thu · W50 · Q4` on the watch and small widget, `week 50` / `Q4` on the medium widget,
  `Friday · leap week` in the leap week. The iPhone and Mac face adds the day in words,
  `the 11th Thursday of Q4 2026`. The converter shows and reads dates in words.
- VoiceOver reads the face as e.g. "nine oh four E M T. Thursday, day 346 of 2026, week 50:
  the 11th Thursday of the fourth quarter." The iPhone and watch UI tests matched exactly this
  label against the clock in that run.
- `EMTKit` moved from `libs/swift` to its own unpublished local package, `apps/apple/EMTKit`,
  so the published library no longer ships app plumbing. Its 39 tests pass on Linux
  (`cd apps/apple/EMTKit && swift test`); the CI workflow does not yet run them on macOS
  (it compiles them only through the app builds).
- The screenshots in `screenshots/` predate draft 6 and still show 0-based labels.

## What CI verified (run 48586557757, 10 December 2026)

https://github.com/wrodenbusch/metric-time/actions/runs/48586557757 — all steps green.

- **Builds:** `EMTPhone` (with `EMTWidgets` and the embedded `EMTWatch`), `EMTWatch` (with
  `EMTWatchWidgets`), `EMTMac` (with `EMTMacWidgets`): no compiler warnings. XcodeGen 2.49
  adds the "Embed Watch Content" phase itself.
- **UI tests, iPhone** (`Tests/PhoneUITests`): the face's accessibility label equals the
  spoken reading computed in the test process from the same clock, at launch and again after
  the next milliday with nothing touched; tapping shows five digits (also matched) and tapping
  again three; a time picker in My Day left open across a minute boundary stays open; typing
  into a My Day name keeps focus ("Wake up early").
- **UI tests, watch** (`Tests/WatchUITests`): the watch face matches the clock the same way;
  swiping left shows My Day.
- **Widget renders** (`Tests/WidgetRenderTests`): small and medium in light and dark, every
  rung of the ladder (two digits, one, date only, expired), and the three Lock Screen
  layouts, drawn with `ImageRenderer` outside WidgetKit (`screenshots/widget-*.png`). These
  show layout, type and colour only. The day line appears as a yellow placeholder because
  `ProgressView(timerInterval:)` is drawn only by the system; container margins and the Lock
  Screen's vibrant rendering are likewise absent.
- **Mac:** the menu bar shows the reading and it changes by itself (.679 to .680 between two captures 90 s apart);
  clicking it opens the panel (`mac-panel.png`), with "Set this Mac's clock…" and Quit
  visible. Set Clock was never pressed.
- **Fixed from screenshots:** the watch drew the asset catalog's *light* colours on its black
  screen (near-invisible digits), so on watchOS `Theme` now uses DESIGN.md's dark values
  directly (`Shared/Theme.swift`); My Day rows had the time picker pushed below the name and
  the system grey background, now centred on the theme's paper and surface colours.

Screenshots in `screenshots/`: every iPhone tab in light and dark, the clock at the
largest Dynamic Type size (wraps, scrolls, nothing clipped sideways), the clock 90 s later,
the open time picker, the watch face on 46 mm and 42 mm (nothing clipped), the watch's My
Day page, the Mac menu bar and panel, and the widget renders.

### Still needs a physical device

Widgets and complications on a real Home Screen, Lock Screen, watch face, Smart Stack and
StandBy, and whether the system honours one timeline entry per 86.4 s (checklist items 3,
4, 15, 20, 21); the Mac desktop widget (needs signing); VoiceOver as heard; pressing Set
Clock and cancelling the administrator prompt.

## Before CI: what was checked on Linux

1. **Syntax.** All 21 Swift files parse with `swiftc -frontend -parse` (Swift 6.1.3, Linux).
   That catches unbalanced braces and malformed declarations. It does not resolve a single
   import, type or method, so it says nothing about whether the SwiftUI/WidgetKit calls exist.
2. **The logic underneath the views.** Everything that is not layout was moved into the
   `EMTKit` package (now `apps/apple/EMTKit`) and is tested there on Linux (39 tests passing): the strings on the face, accessibility wording, when the app
   redraws, which widget timeline entries are created and what each may show, the converter,
   the "My Day" mapping, the explainer text, and the clock-setting command. The views are
   thin on purpose.
3. **One independent read-through** by a separate reviewer of every file that existed at the
   time (not the `#Preview` files or the reworked "My Day" screen, which came after) against the package's
   real API and from knowledge of the Apple SDK: no certain compile error found; eight
   likely-or-possible problems found and fixed (explicit `CGFloat`, the Mac panel's height,
   widget text in vibrant rendering, App Nap, a stale converter date, version keys, ad-hoc
   signing, a gallery preview fixed to one date). A review is not a compiler.
4. **Apple's documentation was consulted** (December 2026) for the WidgetKit refresh budget,
   `ProgressView(timerInterval:)`, widget families per platform, `containerBackground`,
   `TimelineSchedule`, `MenuBarExtra`, the XcodeGen project spec and the macOS `date` manual.
5. `project.yml` parses as YAML. That is all.

## The widget-refresh decision, and what is uncertain about it

A three-digit reading changes every 86.4 s. A widget is not running between refreshes.

- **Digits:** one pre-computed timeline entry per milliday for the next 240 millidays
  (about 5 h 46 min), with a reload requested after 160 (about 3 h 50 min: six or seven
  reloads a day against a documented budget of 40–70; on the watch, 120 and 80 against "up
  to 75 updates per day"). After the precise entries the timeline continues with entries
  that claim less — two digits per centiday for a day, one digit per deciday for three days,
  the date alone for ten — and ends with an entry that shows nothing time-dependent. If the
  system stops reloading the widget it becomes vaguer; it does not show a wrong time. This
  ladder is tested.
- **The day line and ring:** `ProgressView(timerInterval:)`, which the system animates
  without the widget running and without spending budget.
- **The uncertainty:** Apple's guidance is that timeline entries "should" be "at least about
  5 minutes apart", and that WidgetKit "may not update the widget's view exactly at a
  timeline entry's date". Entries 86.4 s apart are outside the first statement. One-minute
  entries appear in Apple's own sample code and are common in shipping clock widgets, so
  this is expected to work, but it has not been observed here. The "Earth Metric Time, calm"
  widget (two digits, entries 14 min 24 s apart, two reloads a day) is entirely inside the
  guidance and is the fallback if a device shows the three-digit widget lagging.
- **Not used:** `Text(date, style: .timer)` and friends render hours, minutes and seconds,
  which is the wrong notation; `Text(date, style: .time)` is not live. So the widgets do not
  show local time at all.

## Asked for and not done

- **Live Activity: deliberately not built.** A Live Activity has to be started by the app,
  ends after at most eight hours (twelve on the Lock Screen), and its text only changes
  through a push or the app updating it — so it cannot be a standing clock, and the only
  system-animated text it offers is in hours and minutes. The one honest use would be a
  countdown to a chosen EMT time, which is a timer feature this release does not have.
- **Localisation:** English only. Spoken forms are English.
- **Editing "My Day" on the watch:** the watch shows the six default times, read-only. On the
  phone, times can be added (up to twelve), renamed, retimed and removed.
- **macOS widgets** are included because they cost nothing (same sources, system small and
  medium), but macOS only loads a sandboxed, signed extension; `project.yml` signs it ad hoc.
- **App Store readiness:** no team, no provisioning, no privacy manifest, no screenshots.
  The Mac app is deliberately not sandboxed (the clock-setting action needs to ask macOS to
  run `/bin/date` as an administrator), which rules out the Mac App Store as it stands.

## Privacy and safety properties, by construction

- No networking code, no analytics, no third-party dependencies. The only stored data are
  two `UserDefaults` values on the device (three-or-five-digit preference, "My Day" times).
- The iPhone and watch apps cannot change the clock. The Mac app changes it only when the
  user presses `Set Clock…` and then authenticates in macOS's own prompt; the command it
  runs is shown first.
- Every stamp is drawn with `Text(verbatim:)`, so it is never auto-linked as an e-mail address.

Bundle identifiers: `org.earthmetrictime.app` (+ `.widgets`, `.watchkitapp`,
`.watchkitapp.widgets`), `org.earthmetrictime.mac` (+ `.widgets`). Licence: none chosen by
the owner; nothing here grants one.
