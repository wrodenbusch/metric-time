#!/usr/bin/env bash
# Device script for the phone emulator: the app, both widgets on the real launcher, a reminder that
# really fires, and captures either side of a milliday boundary.
set -euo pipefail
. tools/emulator/lib.sh
out=screenshots/emulator-phone
mkdir -p "$out"
adb install -r -t app/build/outputs/apk/debug/app-debug.apk
adb shell cmd alarm set-timezone America/New_York
adb logcat -c
start() { adb shell am start -W -n org.earthmetrictime.app/.MainActivity >/dev/null; sleep 3; }
home() { adb shell input keyevent KEYCODE_HOME; sleep 3; }

start; sleep 4
shot "$out" clock
wait_for_boundary 4
shot "$out" clock-rollover-1-before
sleep 7
shot "$out" clock-rollover-2-after

# ---- widgets: pinned through the app's own "Add the ... widget" buttons and the launcher's dialog
tap_text "Learn"; sleep 2
adb shell input swipe 540 1800 540 300 300; adb shell input swipe 540 1800 540 300 300; sleep 2
for w in clock date; do
  tap_text "Add the $w widget"; sleep 3
  shot "$out" "widget-pin-dialog-$w" >/dev/null
  tap_text "Add to home screen" || tap_text "Add automatically" || tap_text "Add"
  sleep 3
  start; tap_text "Learn"; sleep 2
  adb shell input swipe 540 1800 540 300 300; adb shell input swipe 540 1800 540 300 300; sleep 2
done
home
shot "$out" widgets-on-launcher
wait_for_boundary 4
shot "$out" widgets-rollover-1-before
sleep 9
shot "$out" widgets-rollover-2-after
echo "widget alarms:"; adb shell dumpsys alarm | grep -B2 -A6 "WIDGET_TICK" | grep -E "RTC|ELAPSED|WIDGET_TICK|exact|window=" | head -6 | cut -c1-200 || true

# ---- a reminder two to three millidays ahead, entered through the UI, then left to fire
start; tap_text "Remind"; sleep 2
tap_text "Add a reminder"; sleep 2
target="$(python3 -c "
s=float('$(adb shell date -u +%s.%N | tr -d '\r')'); print(f'{(int((s%86400)*1000//86400)+3)%1000:03d}')")"
echo "reminder set for ${target}emt"
tap_text "Time (three digits)"; sleep 1
adb shell input text "$target"; sleep 1
adb shell input keyevent KEYCODE_BACK; sleep 1    # hide the keyboard
tap_text "OK"; sleep 3
tap_text "Allow" || true                           # the notification permission prompt
sleep 2
shot "$out" reminder-set
echo "reminder alarm:"; adb shell dumpsys alarm | grep -A6 "REMINDER_FIRE" | grep -E "RTC|REMINDER_FIRE|exact|window=|origWhen" | head -5 | cut -c1-200 || true
home
# Wait for the target reading, then a few seconds more.
sleep "$(python3 -c "
s=float('$(adb shell date -u +%s.%N | tr -d '\r')'); n=s%86400; t=int('$target')*86.4
print(f'{((t-n)%86400)+6:.1f}')")"
adb shell cmd statusbar expand-notifications; sleep 3
shot "$out" reminder-fired
echo "posted notification:"; adb shell dumpsys notification --noredact | grep -A12 "pkg=org.earthmetrictime.app" | grep -E "android.title|android.text|postTime|when=" | head -4 | cut -c1-200 || true
adb shell cmd statusbar collapse

echo "requested permissions:"; adb shell dumpsys package org.earthmetrictime.app | grep -A8 "requested permissions:" | grep "android.permission" | tr -d ' ' | sort | tr '\n' ' '; echo
echo "crashes: $(adb logcat -d | grep -c 'FATAL EXCEPTION' || true)"
