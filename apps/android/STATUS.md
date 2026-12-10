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
| Lint, all four modules | `tools/dgradle lintDebug` | 0 errors; 14 warnings (see below) |
| `face` unit tests | `tools/dgradle :face:testDebugUnitTest` | 5 pass |
| `app` unit tests (JVM + Robolectric, SDK 36) | `tools/dgradle :app:testDebugUnitTest` | 30 pass |
| `wear` unit tests (Robolectric, SDK 36) | `tools/dgradle :wear:testDebugUnitTest` | 10 pass |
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

### On emulators

- **Phone app** installed and opened on Android 16; the clock screen showed `.343` when the device's own
  UTC clock implied `.343`; no crash in the log. Only this one screen was captured on a device.
- **Watch app** on Wear OS 6: showed the reading matching the device clock.
- **Tile**: added through the system debug interface and displayed by the system's tile renderer with the
  matching reading.
- **Watch face (Watch Face Format, version 3)**: accepted and loaded by the system's declarative
  watch-face runtime with no error, and it displayed the correct milliday reading and `2026@346`,
  `Thu · w49 · q3` with the watch set to New York, to Honolulu (where the local date was the previous
  day — the face correctly showed the UTC date) and to Kolkata (a half-hour offset). In ambient mode it
  showed two digits and the outline ring, as designed.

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

## Never executed — treat as unverified

- **Widgets on a real launcher.** Never placed on a home screen. Rendering and alarm scheduling are
  verified only under Robolectric; real alarm punctuality, behaviour in Doze, and resizing are untested.
- **Reminders on a device.** Never fired on an emulator or phone; the notification-permission prompt and
  the reboot path were not exercised outside Robolectric.
- **The complication on a watch face.** The data source is unit-tested only; it was never shown in a
  complication slot (the bundled watch face has none).
- **Ticking over time.** Every device check was a single capture. Nobody watched a widget, tile or watch
  face cross a milliday boundary, a midnight, a year end or a leap week on a device. For the watch face
  those cases are covered only by the arithmetic checker; how often the system re-evaluates expressions
  in ambient mode is an assumption (about once a minute).
- **TalkBack itself.** The spoken strings are asserted as accessibility semantics; no screen reader was
  run. Only "five thirty-four E M T" comes from the specification; how other readings are spoken
  ("five oh seven", "five hundred") is this app's choice.
- **The official Watch Face Format validator** (`google/watchface`) was not run: building it was declined
  by this session's permission system, and its XSD 1.1 schema cannot be checked with libxml2. The face
  was instead loaded by the real runtime, as above. Google Play's own watch-face checks (memory
  footprint) were not run.
- **Release builds** compile and shrink but were never installed or run. There is no signing key.
- **Physical devices, other screen sizes on device, right-to-left layouts, languages other than English.**

## Known rough edges

- Lint warnings (14): string formats that could be plurals (4), `targetCellWidth/Height` unused below
  API 31 (4), `SharedPreferences.edit` KTX suggestions (3), `allowBackup` deprecation on wear (1),
  `watch_face_info` reported unused and resource shrinking off in the watch-face module (2, both required
  by the format).
- The widget's ring bitmap keeps its colours until the next tick after a light/dark switch (≤ 86.4 s).
- The debug watch APK is 40 MB because it bundles the tile renderer for JVM screenshots; release is 2.2 MB.
- The wear app and the phone app share the application id `com.earthmetrictime.app`; the watch face is
  `com.earthmetrictime.app.watchface`.
- Licence: none chosen by the owner. No licence file is included and the manifests carry no licence field.
