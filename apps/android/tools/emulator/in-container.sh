#!/usr/bin/env bash
# Runs INSIDE the emulator container (see ./run). Boots a headless emulator, installs APKs,
# runs the given device script, and shuts the emulator down again.
#   in-container.sh <avd-name> <system-image> <device-profile> <script-to-run-when-booted>
set -euo pipefail
avd="$1"; image="$2"; profile="$3"; script="$4"
sdk="$ANDROID_HOME"
export PATH="$sdk/platform-tools:$sdk/emulator:$sdk/cmdline-tools/latest/bin:$PATH"

if ! emulator -list-avds | grep -qx "$avd"; then
  echo no | avdmanager create avd -n "$avd" -k "$image" -d "$profile" --force >/dev/null
fi
emulator -avd "$avd" -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect \
  -no-metrics -memory 3072 -cores 4 -accel on >/cache/emulator-"$avd".log 2>&1 &
emu=$!
trap 'adb emu kill >/dev/null 2>&1 || true; wait $emu 2>/dev/null || true' EXIT

adb wait-for-device
# One blocking wait for boot, bounded at 14 minutes. adbd restarts during boot, so each probe may fail.
echo "waiting for boot"
until [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ]; do
  if [ "$SECONDS" -gt 840 ]; then echo "emulator did not boot in 14 minutes" >&2; adb devices; exit 1; fi
  sleep 3
done
echo "booted after ${SECONDS}s"
adb shell input keyevent KEYCODE_WAKEUP || true
bash "$script"
