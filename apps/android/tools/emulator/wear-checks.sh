#!/usr/bin/env bash
# Device script for the Wear OS emulator: installs the watch app and the watch face, makes the face
# active, and takes screenshots next to the device's own UTC clock so the reading can be checked.
set -euo pipefail
out=screenshots/emulator-wear
mkdir -p "$out"
adb install -r -t wear/build/outputs/apk/debug/wear-debug.apk
adb install -r -t watchface/build/outputs/apk/debug/watchface-debug.apk

# The emulator reports "charging", and Wear OS covers the watch face with its charging screen.
adb shell dumpsys battery unplug
home() { adb shell am start -a android.intent.action.MAIN -c android.intent.category.HOME >/dev/null; }

shot() { # name
  local s; s="$(adb shell date -u +%s | tr -d '\r')"
  adb exec-out screencap -p > "$out/$1.png"
  python3 - "$s" "$1" <<'PY'
import sys
s = int(sys.argv[1]); d = s // 86400; n = s % 86400
print(f"{sys.argv[2]}: device UTC second {s} -> expected reading .{n * 1000 // 86400:03d} (unix day {d})")
PY
}

# Honolulu is included because its local date is often the day before the UTC date: the face must
# show the UTC date. Kolkata has a half-hour offset.
for tz in America/New_York Pacific/Honolulu Asia/Kolkata; do
  adb shell cmd alarm set-timezone "$tz" || adb shell service call alarm 3 s16 "$tz" || true
  adb shell am broadcast -a com.google.android.wearable.app.DEBUG_SURFACE \
    --es operation set-watchface --es watchFaceId com.earthmetrictime.app.watchface | tail -2
  sleep 6
  adb shell input keyevent KEYCODE_WAKEUP
  home
  sleep 3
  shot "watchface-$(echo "$tz" | tr '/' '-')"
done

# Ambient mode: the face must fall back to two digits.
adb shell input keyevent KEYCODE_SLEEP
sleep 5
shot watchface-ambient
adb shell input keyevent KEYCODE_WAKEUP
sleep 2

adb shell am start -W -n com.earthmetrictime.app/com.earthmetrictime.wear.WearActivity >/dev/null
sleep 4
shot watch-app
adb logcat -d -t 400 | grep -iE "watchface|wff|earthmetric" | grep -iE "error|exception|invalid|fail" | tail -15 || true

# The tile, shown by the system's own tile renderer.
adb shell am broadcast -a com.google.android.wearable.app.DEBUG_SURFACE --es operation add-tile \
  --ecn component com.earthmetrictime.app/com.earthmetrictime.wear.EmtTileService | tail -1
sleep 2
# Tiles sit beside the watch face: go home and swipe to the first one.
home
sleep 3
adb shell input swipe 400 227 60 227 200
sleep 6
shot tile
