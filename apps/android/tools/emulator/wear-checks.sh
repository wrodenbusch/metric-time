#!/usr/bin/env bash
# Device script for the Wear OS emulator. Installs the watch app, the watch face and the
# complication probe face, and captures each next to the device's own UTC clock.
set -euo pipefail
. tools/emulator/lib.sh
out=screenshots/emulator-wear
mkdir -p "$out"
adb install -r -t wear/build/outputs/apk/debug/wear-debug.apk
adb install -r -t watchface/build/outputs/apk/debug/watchface-debug.apk
adb install -r -t tools/emulator/complication-probe/build/outputs/apk/debug/complicationProbe-debug.apk

# The emulator reports "charging", and Wear OS covers the watch face with its charging screen.
adb shell dumpsys battery unplug
home() { adb shell am start -a android.intent.action.MAIN -c android.intent.category.HOME >/dev/null; }
set_face() {
  adb shell am broadcast -a com.google.android.wearable.app.DEBUG_SURFACE \
    --es operation set-watchface --es watchFaceId "$1" | tail -1
}

# A freshly booted image shows its "Hello" setup screen for a while; let it settle before capturing.
set_face com.earthmetrictime.app.watchface
sleep 45
adb shell input keyevent KEYCODE_WAKEUP; home; sleep 5

# Honolulu is included because its local date is often the day before the UTC date: the face must
# show the UTC date. Kolkata has a half-hour offset.
for tz in America/New_York Pacific/Honolulu Asia/Kolkata; do
  adb shell cmd alarm set-timezone "$tz"
  sleep 4
  adb shell input keyevent KEYCODE_WAKEUP; home
  sleep 3
  echo "device local time in $tz: $(adb shell "date '+%Y-%m-%d %H:%M %Z'" | tr -d '\r')"
  shot "$out" "watchface-$(echo "$tz" | tr '/' '-')"
done

# Across a milliday boundary: the third digit must change at the boundary.
wait_for_boundary 4
adb shell input keyevent KEYCODE_WAKEUP
shot "$out" watchface-rollover-1-before
sleep 7
adb shell input keyevent KEYCODE_WAKEUP
shot "$out" watchface-rollover-2-after

# Ambient mode: the face must fall back to two digits.
adb shell input keyevent KEYCODE_SLEEP
sleep 6
shot "$out" watchface-ambient
adb shell input keyevent KEYCODE_WAKEUP
sleep 2

# The complication data source, shown by a probe face with three slots.
set_face com.earthmetrictime.app.probe
sleep 12
adb shell input keyevent KEYCODE_WAKEUP; home; sleep 4
shot "$out" complications
wait_for_boundary 4
adb shell input keyevent KEYCODE_WAKEUP
shot "$out" complications-rollover-1-before
sleep 7
adb shell input keyevent KEYCODE_WAKEUP
shot "$out" complications-rollover-2-after
sleep 25
adb shell input keyevent KEYCODE_WAKEUP
shot "$out" complications-rollover-3-later
set_face com.earthmetrictime.app.watchface
sleep 5

adb shell am start -W -n com.earthmetrictime.app/com.earthmetrictime.wear.WearActivity >/dev/null
sleep 4
shot "$out" watch-app

# The tile, shown by the system's own tile renderer: tiles sit beside the watch face.
adb shell am broadcast -a com.google.android.wearable.app.DEBUG_SURFACE --es operation add-tile \
  --ecn component com.earthmetrictime.app/com.earthmetrictime.wear.EmtTileService | tail -1
sleep 2
home
sleep 3
adb shell input swipe 400 227 60 227 200
sleep 6
shot "$out" tile
echo "crashes: $(adb logcat -d | grep -c 'FATAL EXCEPTION' || true)"
