# Status — apps/android

Built and tested on Linux, 2026-12-10, entirely in Docker (`gradle:9.9.3-jdk21`; Android Gradle Plugin
9.5.3, Kotlin 2.5.0, compile SDK 37.2, Compose BOM 2026.12.00). No Android tooling is installed on the
host. An emulator **was** possible: `/dev/kvm` is usable from an unprivileged container when the
container is given the device and its group (no `--privileged`, no added capabilities), so the phone app,
the watch app, the tile and the watch face were also run on real system images. The host clock was never
touched; the only device settings changed were the emulators' own time zone and battery state.

## Verified — what was run and what passed

| Check | Command | Result |
|---|---|---|
| Debug APKs: `app`, `wear`, `watchface` | `tools/dgradle assembleDebug` | built |
| Unsigned release APKs (R8 on) | `tools/dgradle :app:assembleRelease :wear:assembleRelease :watchface:assembleRelease` | built; never installed |
| Lint, all four modules | `tools/dgradle lintDebug` | 0 errors; 17 warnings (see below) |
| `face` unit tests (spoken forms against all 1 000 `spoken` vectors) | `tools/dgradle :face:testDebugUnitTest` | 5 pass |
| `app` unit tests (JVM + Robolectric, SDK 36) | `tools/dgradle :app:testDebugUnitTest` | 30 pass |
| `wear` unit tests (Robolectric, SDK 36) | `tools/dgradle :wear:testDebugUnitTest` | 10 pass |
| Continuous integration | `.github/workflows/android.yml` | all of the above plus a phone-emulator check, on every push; see the Actions tab |
| Watch face arithmetic | `python3 watchface/tools/gen_watchface.py --check` | 14 784 evaluations agree with `reference/emt_ref.py` |
| Wear OS 6 emulator (API 36, round) | `tools/emulator/run wear tools/emulator/wear-checks.sh` | see "On emulators" |
| Android 16 emulator (API 36) | `tools/emulator/run phone tools/emulator/phone-checks.sh` | see "On emulators" |

The library these apps are built on passes the whole of `vectors/vectors.json` (see `libs/kotlin/STATUS.md`).

What the unit tests cover:

- **Logic (plain JVM):** local ↔ EMT conversion through the instant (including 1 January 2027 →
  `2026@368.500`), typed input in every parseable form plus rejection of `someone@example.com` and other
  non-stamps, the share text, the schedule mapped onto the worldwide clock in winter and summer, the
  next daylight-saving change, reminder occurrence arithmetic across a year end, reminder storage.
- **Android behaviour (Robolectric):** the merged manifest requests no network permission and nothing
  beyond the documented set; resource colours equal the shared palette in day and night; the clock
  widget's accessibility text is "five thirty-four E M T"; the date widget's text and leap-week line; the
  widget tick is an `RTC` (non-wakeup) alarm at exactly the next reading change, falls back to the next
  centiday without exact alarms, and nothing is scheduled with no widgets; a reminder is scheduled at
  the right millisecond, posts its notification and reschedules.
- **Accessibility semantics (Compose test):** the clock screen exposes "five thirty-four E M T",
  "2026 at day 346, five thirty-four E M T" and a description of the dial.
- **Wear:** no permissions at all; short text `534`, long text `2026@346.534`, ranged value 0.534 of
  0–1; a 60-entry timeline with contiguous 86.4 s intervals, correct across midnight, and a dash as the
  out-of-data fallback; the tile timeline (30 entries plus a reading-less default, 20-minute freshness).

### Screenshots (committed)

- `screenshots/phone/` — 13 images rendered on the JVM (Robolectric native graphics + Roborazzi) from the
  real composables and the real widget `RemoteViews`, at `2026@346.534` seen from New York: clock (light,
  dark, five digits, landscape), converter (light, dark), my day (light, dark), reminders (light, dark),
  explainer, widgets (light, dark).
- `screenshots/wear/` — watch app, tile (inflated by the real tile renderer library), tile fallback.
- `screenshots/emulator-wear/`, `screenshots/emulator-phone/` — captures from running emulators.

### On emulators — exactly what was observed

Every capture in `screenshots/emulator-*/` was looked at after the final run. Each line of the scripts'
output pairs a capture with the device's own UTC clock, so "expected" below is computed, not assumed.
The emulators' clocks were left alone (they follow real time); only their time zone and battery state
were changed. All on 2026-12-10, unix day 20797 (`2026@346`).

**Wear OS 6 (API 36, 454 px round)** — `tools/emulator/run wear tools/emulator/wear-checks.sh`

| Capture | Device state | Expected | Shown |
|---|---|---|---|
| `watchface-America-New_York` | local 2026-12-10 04:07 EST | `.380` | `.380`, `2026@346`, `Thu · w49 · q3` |
| `watchface-Pacific-Honolulu` | local 2026-12-**09** 23:07 HST | `.380`, UTC date | `.380`, `2026@346`, `Thu · w49 · q3` |
| `watchface-Asia-Kolkata` | local 2026-12-10 14:37 IST (+5:30) | `.380` | `.380`, `2026@346`, `Thu · w49 · q3` |
| `watchface-rollover-1-before` / `-2-after` | 3.9 s before / 3.4 s after a milliday boundary | `.380` → `.381` | `.380` → `.381` |
| `watchface-ambient` | ambient mode | two digits | `.38`, outline ring |
| `complications` (probe face) | — | `.381` | short `381` · `emt`; long `2026@346.381` · `Thu · w49 · q3`; ranged `0.381` of 0 to 1 |
| `complications-rollover-1-before` / `-2-after` / `-3-later` | 3.9 s before / 3.4 s after / 28.7 s after a boundary | `.381` → `.382` | `381` → `382` → `382` in all three slots |
| `watch-app` | — | `.382` | `.382`, `2026@346`, `Thu · w49 · q3`, `14:40 local` |
| `tile` | added via the system debug interface, shown by the system tile renderer | `.382` | `.382`, `2026@346`, `Thu · w49 · q3` |

Crashes in the log: 0. The watch face was loaded by the system's declarative watch-face runtime with no
error in the log. The complication was shown through `tools/emulator/complication-probe`, a test-only
face with three slots that default to this project's data source (the shipped face has no slot).

One thing learned about complications: the timeline is honoured only when the watch face redraws. On
the probe face as first written (nothing on it changing), the complication still read the old milliday
3.4 s after a boundary; once the probe face had a seconds readout, forcing a redraw every second, it had
switched by 3.3 s. So on a face that redraws once a minute, an EMT complication can be up to about a
minute late (it shows the previous reading). The first observation was from an earlier run and its
capture was not kept. This is stated in the README and in the data source's documentation.

**Android 16 phone (API 36)** — `tools/emulator/run phone tools/emulator/phone-checks.sh`

| Capture | What was done | Expected | Shown |
|---|---|---|---|
| `clock` | app opened, zone New York | `.374` | `.374`, `2026@346.374`, local 03:59, UTC−05:00 |
| `clock-rollover-1-before` / `-2-after` | 3.9 s before / 3.5 s after a boundary | `.374` → `.375` | `.374` → `.375` (face and stamp) |
| `widget-pin-dialog-clock`, `-date` | the app's "Add the … widget" buttons | launcher's dialog with a real preview | clock preview shows `.534`; date preview shows `2026@346` and the calendar line |
| `widgets-on-launcher` | "Add to home screen" tapped for both | `.375` | clock widgets `.375`; date widgets `2026@346`, `Thursday · week 49 · quarter 3` |
| `widgets-rollover-1-before` / `-2-after` | 3.9 s before / 5.9 s after a boundary, on the home screen | `.375` → `.376` | `.375` → `.376` |
| `reminder-set` | reminder for `379emt` entered through the UI | — | listed as `379emt`, "04:05 your time, next 2026@346", on |
| `reminder-fired` | waited; notification shade opened 9.1 s after `.379` began | a notification | "Earth Metric Time · now — 379emt — 04:05 your time" |

Crashes in the log: 0 (printed by the corrected script). The emulator kept its state from the earlier
run, so the launcher shows two clock and two date widgets (all four ticked), and the reminders list
also shows the earlier `367emt` reminder, which had fired in that run and now reads "next 2026@347":
`dumpsys alarm` showed it re-armed as `RTC_WAKEUP`, `window=0`, for 2026-12-11 03:48:28.800 — the
next-day re-arm, observed on a device. The same dump showed the widget tick as `type=RTC` (non-wakeup),
`window=0`, `exactAllowReason=policy_permission`, due exactly at the start of the next milliday, and the
new reminder as `RTC_WAKEUP`, `window=0`, due at 04:05:45.600, exactly the start of `.379`.

**In CI** (GitHub's Ubuntu runners provide KVM): `tools/emulator/phone-ci.sh` boots an Android 16
emulator on every push, reads the stamp off the screen, requires it to equal the reference
implementation applied to the device's own clock, and requires it to change across one milliday boundary.

## Answers to the open questions in the assignment

- **Can the Watch Face Format compute a decimal fraction of the UTC day? Yes**, with version 3
  (Wear OS 5.1, API 35+). There is no UTC time-of-day source, but
  `([SECONDS_IN_DAY] − [TIMEZONE_OFFSET_MINUTES_DST]·60 + 86400) % 86400` gives UTC seconds of the day,
  and the week-year and day number follow from `[HOURS_SINCE_EPOCH]`. The format has no variables, so the
  XML is generated (`watchface/tools/gen_watchface.py`). Its documentation does not say whether
  arithmetic is 32- or 64-bit; every intermediate is kept below 2^24 and the checker evaluates both ways.
  Limits: valid for 2001–2099; watches older than Wear OS 5.1 cannot install this face.
- **Widget updating.** There is no launcher-side way to show a custom-computed time today (`TextClock`
  only formats hours/minutes/seconds; `updatePeriodMillis` ≥ 30 min; WorkManager ≥ 15 min; Remote Compose
  for widgets is still alpha). Chosen: one **non-wakeup exact alarm** at the millisecond of the next
  reading change, re-armed on each tick. It never wakes the device; a missed tick is delivered on wake.
  Costs, honestly: up to one broadcast and one small bitmap per 86.4 s while the device is awake —
  including awake-with-screen-off, where nobody is looking; a brief stale reading right after wake until
  the overdue alarm lands; and a dependency on the exact-alarm permission. Without that permission the
  clock widget drops to two digits on an inexact alarm. Battery impact was **not measured**.
- **Alarms in EMT.** Implemented as daily *reminders* at a three-digit reading: exact
  `setExactAndAllowWhileIdle` alarms that post a high-priority notification, re-armed daily and after
  reboot. They are not full-screen ringing alarms. The app declares `USE_EXACT_ALARM` (Android 13+),
  which Google Play allows only for alarm-clock and calendar apps; this is a clock app with alarms, but
  that is a policy judgement the owner should confirm before publishing. On Android 12/12L it uses
  `SCHEDULE_EXACT_ALARM` and warns if the user has revoked it. `POST_NOTIFICATIONS` is requested when a
  reminder is first switched on.
- **Glance or RemoteViews?** Plain `RemoteViews`: the clock widget is a single bitmap of the shared face
  (so it is identical to the app and renders in JVM tests), the date widget is text plus a small ring.

## Design: where Android and the Apple apps agree and differ

Compared against `apps/apple/DESIGN.md` (which says of itself that it has not yet been seen on a
screen; the Android screens have).

**Brought into line (constants):**

- Colour: Android now uses the Apple tokens exactly — paper `#F6F2EA` / night ink `#0B1220`, surface,
  primary, secondary, tertiary, track, and the single accent *sun* `#AD4E08` / `#FFB23E` (previously an
  Android-only "ember" red-orange on a warmer paper). A test keeps the resource colours equal to the
  palette. The watch uses the dark values on true black, as the Apple watch app does.
- The elapsed part of the day is drawn in the accent (it was ink).
- The point is a solid accent disc, 0.15 of the digit size across, on the baseline, 0.05 clear of the
  first digit (it was a full-stop glyph) — on the phone, the widget and the watch app.
- Digits beyond the third are half size in the secondary colour (they were full size).
- Stamps are monospace, medium weight, primary colour, verbatim (they were light sans with a grey `@`).
- Small labels are semibold, tracked, tertiary; the local-time heading reads `YOUR TIME`.
- Launcher icon: night-ink ground, accent line and point (it was paper).
- Words: same spoken forms (the specification's), same calendar line `Thursday · week 49 · quarter 3`.

**Still different — open design decisions for the owner, not guessed at:**

1. **Ring or line.** The largest difference. Apple draws the day as a horizontal line with the point
   riding above it ("a sun over a horizon"); Android draws it as a ring with `.000` at the top and the
   reading in the middle. Both share the idea (the day as one stroke, elapsed part in the accent, one
   point for now), not the shape. A ring suits a round watch and a square widget; a line suits Apple's
   system-drawn widget bar. One should probably be chosen per surface type and used on both platforms.
2. **Where the point sits.** Apple: above the line, 4 pt clear. Android: on the ring, at the tip of the
   elapsed arc, with a halo.
3. **Ticks.** Apple: nine, below the line, between the ends. Android: ten round the ring (one at
   `.000`), plus the digits 0–9 and centiday ticks on the phone's large face.
4. **Layout of the face.** Apple: left-aligned column — label, reading, line, stamp, calendar line.
   Android: centred — label, ring with the reading inside, stamp, calendar line. Order of stamp and
   calendar line is the same; local time is below a divider on both.
5. **Local time block.** Apple shows the time-zone name; Android shows the UTC offset.
6. **A person's own day.** Apple: one thin secondary line under the day line. Android: two coloured
   bands inside the ring (asleep, at work), which use two further colours the Apple palette does not have.
7. **Motion.** Apple specifies a 0.6 s numeric roll on a digit change (off under Reduce Motion).
   Android changes digits without animation. Not implemented here.
8. **Widgets when the system stops refreshing them.** Apple's timeline drops digits step by step
   (three, two, one, date only, "open to refresh"). Android's widget cannot know it is stale; it shows
   three digits, or two when exact alarms are unavailable. The Wear tile and complication do fall back
   to a reading-less face when their timeline runs out. Apple also has a separate two-digit "calm"
   widget; Android does not.
9. **Widget content.** Apple's small widget carries label, reading, day line, date and `Thu · W49 · Q3`.
   Android's clock widget is the ring and reading only; the date is a second widget. Apple writes
   `W49 · Q3`, Android `w49 · q3` on small surfaces.
10. **Platform limits on Android.** The Wear tile and the watch face still draw the point as a glyph and
    the date in the system sans, because their layout languages offer no baseline-aligned disc or
    monospace family that was verified here.
11. **Screen-reader sentence.** Apple reads the whole face as one sentence ("five thirty-four E M T.
    Thursday, day 346 of 2026, week 49, quarter 3."). Android exposes the reading, the stamp ("2026 at
    day 346, five thirty-four E M T") and the calendar line as separate items.

## Never executed — treat as unverified

- **Widgets beyond what the table above shows.** They were on a real launcher for about a minute and
  crossed one boundary. Behaviour over hours, in Doze, after reboot, when resized, and the battery cost
  are untested. The exact-alarm-denied fallback (two digits) was exercised only under Robolectric.
- **Reminders beyond what the table shows.** Two fired and one was seen re-armed for the next day; a
  second-day firing and the reboot path ran only under Robolectric.
- **Long-running behaviour of anything.** Each rollover check is one boundary. Nothing was watched
  across midnight UTC, a year end or a leap week on a device; for the watch face those cases are covered
  only by the arithmetic checker. How often a watch face is redrawn in ambient mode was not measured.
- **The complication on other people's watch faces**, and the 30-minute refresh of its timeline.
- **TalkBack itself.** The spoken strings are asserted as accessibility semantics; no screen reader was
  run. The wording is the specification's (SPEC §3) and is tested against the `spoken` vectors.
- **The official Watch Face Format validator** (`google/watchface`) was not run: building it was declined
  by this session's permission system, and its XSD 1.1 schema cannot be checked with libxml2. The face
  was instead loaded by the real runtime, as above. Google Play's own watch-face checks (memory
  footprint) were not run.
- **Release builds** compile and shrink but were never installed or run. There is no signing key.
- **Physical devices, other screen sizes on device, right-to-left layouts, languages other than English.**

## Known rough edges

- Lint warnings (17): string formats that could be plurals (4), attributes that only take effect on
  newer Android versions — `targetCellWidth/Height`, `previewLayout`, `textFontWeight` (7),
  `SharedPreferences.edit` KTX suggestions (3), `allowBackup` deprecation on wear (1), `watch_face_info`
  reported unused and resource shrinking off in the watch-face module (2, both required by the format).
- The widget's ring bitmap keeps its colours until the next tick after a light/dark switch (≤ 86.4 s).
- The debug watch APK is 40 MB because it bundles the tile renderer for JVM screenshots; release is 2.2 MB.
- The wear app and the phone app share the application id `com.earthmetrictime.app`; the watch face is
  `com.earthmetrictime.app.watchface`.
- Licence: none chosen by the owner. No licence file is included and the manifests carry no licence field.
