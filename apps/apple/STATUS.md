# Status — apps/apple

# UNTESTED

**Nothing in this directory has ever been compiled, linked, launched or seen on a screen.**
It was written on a Linux machine with no Xcode and no Apple SDK. Treat every file as a
careful first draft. `BUILD-ON-MAC.md` has the exact commands to generate, build, run and
screenshot it on a Mac, and a ranked list of the places most likely to need fixing.

## What exists

| Piece | Files | State |
|---|---|---|
| iPhone/iPad app: clock, converter both ways, "My Day", explainer | `iOS/`, `Shared/` | written, never compiled |
| Widget extension: Home Screen small and medium, Lock Screen circular/rectangular/inline, StandBy (uses small), Mac desktop | `Widgets/` | written, never compiled |
| Apple Watch app, complications (circular, corner, inline, rectangular), Smart Stack (rectangular) | `Watch/`, `Widgets/` | written, never compiled |
| Mac menu-bar app with converter panel and "Set this Mac's clock" | `Mac/` | written, never compiled; the clock-setting action has never been run |
| XcodeGen project | `project.yml` | never run through XcodeGen |
| Colour assets and app icons | `Shared/Assets.xcassets`, `tools/make_assets.py` | generated and the icon looked at; never run through Xcode's asset compiler |
| `#Preview` blocks for every view and every widget family (the widget ones step through three digits, two, one, date only, expired) | `*Previews.swift` in each directory | written, never compiled; macros are the least checkable code here, so each directory's previews are in one file that nothing else refers to and that can simply be deleted |
| Design description | `DESIGN.md` | describes intent; no value in it has been checked on a device |

## What was actually checked, and how far that goes

1. **Syntax.** All 21 Swift files parse with `swiftc -frontend -parse` (Swift 6.1.3, Linux).
   That catches unbalanced braces and malformed declarations. It does not resolve a single
   import, type or method, so it says nothing about whether the SwiftUI/WidgetKit calls exist.
2. **The logic underneath the views.** Everything that is not layout was moved into the
   `EMTKit` library in `libs/swift` and is tested there on Linux (77 tests passing; see
   `libs/swift/STATUS.md`): the strings on the face, accessibility wording, when the app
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

Bundle identifiers: `com.earthmetrictime.app` (+ `.widgets`, `.watchkitapp`,
`.watchkitapp.widgets`), `com.earthmetrictime.mac` (+ `.widgets`). Licence: none chosen by
the owner; nothing here grants one.
