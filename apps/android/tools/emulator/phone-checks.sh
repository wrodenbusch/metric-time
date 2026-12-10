#!/usr/bin/env bash
# Device script for the phone emulator: installs the app, opens it, and takes a screenshot next to
# the device's own UTC clock. Also lists what the app has asked the system for.
set -euo pipefail
out=screenshots/emulator-phone
mkdir -p "$out"
adb install -r -t app/build/outputs/apk/debug/app-debug.apk
shot() {
  local s; s="$(adb shell date -u +%s | tr -d '\r')"
  adb exec-out screencap -p > "$out/$1.png"
  python3 - "$s" "$1" <<'PY'
import sys
s = int(sys.argv[1]); n = s % 86400
print(f"{sys.argv[2]}: device UTC second {s} -> expected reading .{n * 1000 // 86400:03d}")
PY
}
adb shell cmd alarm set-timezone America/New_York || true
adb logcat -c
adb shell am start -W -n com.earthmetrictime.app/.MainActivity >/dev/null
sleep 6
shot clock
echo "requested permissions:"; adb shell dumpsys package com.earthmetrictime.app | grep -A8 "requested permissions:" | grep "android.permission" | tr -d ' ' | sort | tr '\n' ' '; echo
echo "crashes: $(adb logcat -d | grep -c 'FATAL EXCEPTION' || true)"
