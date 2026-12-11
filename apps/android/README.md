# Earth Metric Time for Android and Wear OS

A decimal clock and calendar for everyday use: the time of day as a fraction of the UTC day (`.534`),
the date as a year and a day number (`2026@346`). One Gradle project:

| Module | What it is |
|---|---|
| `app` | The phone app (`org.earthmetrictime.app`): clock, converter, "my day", EMT reminders, explainer, and two home-screen widgets |
| `wear` | The Wear OS app: watch app, complication data source, tile |
| `watchface` | A Watch Face Format watch face (a resource-only APK, no code) |
| `face` | Shared by all of them: the day ring, the palette, the spoken readings |
| `tools/emulator/complication-probe` | Test fixture only: a bare watch face with three complication slots, used to see the complication on an emulator |

The calendar and all written forms come from `libs/kotlin` (an included build) — there is one
implementation, and it passes the shared test vectors.

## Look

See `screenshots/`. `phone/` and `wear/` are rendered on the JVM at a fixed instant; `emulator-phone/`
and `emulator-wear/` are captures from real Android 16 / Wear OS 6 emulators.

The face is the same on every surface: the whole UTC day as one ring with `.000` at the top, the part
already elapsed drawn in the one accent colour (*sun*), a sun disc at *now*, ten ticks at the tenths of
the day, and the reading in light tabular numerals behind a sun-coloured point. Paper by day, night ink
by night. Colours and type follow `apps/apple/DESIGN.md`; the shape of the day (a ring here, a line
there) is an open decision recorded in `STATUS.md`.

## Build

Nothing Android-related needs to be installed; everything runs in Docker:

```sh
tools/dgradle assembleDebug                     # app, wear and watchface debug APKs
tools/dgradle test lintDebug                    # unit tests and lint
tools/dgradle :app:recordRoborazziDebug :wear:recordRoborazziDebug     # re-render screenshots/
python3 watchface/tools/gen_watchface.py --check                        # watch face arithmetic
tools/emulator/run wear  tools/emulator/wear-checks.sh                  # needs /dev/kvm
tools/emulator/run phone tools/emulator/phone-checks.sh
```

With Android Studio or a local SDK, `./gradlew assembleDebug` works as usual (JDK 17+, compile SDK 37.2).
Release builds are unsigned on purpose; no signing key exists in this repository.

## Privacy and permissions

The phone app has no `INTERNET` permission and so cannot use the network; there are no analytics.
A test fails if a network permission ever appears. Its permissions are `USE_EXACT_ALARM`
(`SCHEDULE_EXACT_ALARM` on Android 12/12L), `POST_NOTIFICATIONS` and `RECEIVE_BOOT_COMPLETED`, all for
reminders and the widget tick. The watch app requests no permissions at all. Backup is disabled.

## How the things that tick are kept right

A three-digit reading changes every 86.4 s, which none of Android's built-in clocks can show.

- **In the app** a coroutine sleeps until the exact instant the shown reading changes; no per-frame work.
- **Home-screen widgets** use one *non-wakeup* exact alarm set for the millisecond of the next change.
  It never wakes a sleeping phone; a missed tick is delivered as the device wakes. Cost while awake: one
  small redraw per 86.4 s. If exact alarms are unavailable the clock widget shows two digits (`.53`,
  14.4 minutes) rather than a third it cannot keep honest. Details and trade-offs are in
  `app/src/main/kotlin/org/earthmetrictime/app/widget/EmtWidgets.kt` and `STATUS.md`.
- **Complication and tile** hand the system a timeline: one entry per milliday, each valid for exactly
  its 86.4 s, so the watch switches entries itself without running the app.
  A complication changes only when the watch face it sits on redraws, so on a face that redraws once
  a minute (or in ambient mode) its three digits can lag by up to about a minute. It then shows the
  previous reading, never an invented one. The bundled watch face computes the reading itself and
  does not lag.
- **Watch face**: the Watch Face Format's expression language *can* compute the fraction of the UTC day
  (from local seconds of day minus the UTC offset) and the week-year date. In ambient mode, where faces
  redraw about once a minute, it shows two digits.

## The year is the week-year

`2026@368` is 1 January 2027. The apps never copy a calendar year into a stamp; every conversion goes
through the instant. The day number counts from 0; weeks and quarters are shown counted from 1, as on
any calendar (SPEC §3a): `Thursday · week 50 · Q4` on the phone, `Thu · W50 · Q4` on the watch,
`Thursday · leap week` on days 364–370, which belong to no quarter. The clock and converter screens
also write the day out — "the 11th Thursday of Q4 2026" — in the specification's English wording.
