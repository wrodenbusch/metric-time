#!/usr/bin/env bash
# The cheap device checks, with assertions, for CI (and for `tools/emulator/run phone` locally):
# install, launch, read the clock off the screen and compare it with the reference implementation
# applied to the device's own UTC clock, then do the same on both sides of a milliday boundary.
# Run from apps/android. Exits non-zero on any mismatch or crash.
set -euo pipefail
. tools/emulator/lib.sh
out="${EMT_CI_OUT:-build/emulator-ci}"
mkdir -p "$out"

now() { adb shell date -u +%s.%N | tr -d '\r'; }

# check <name>: the stamp on screen must be the reference's stamp for the device clock just before
# or just after the screen was read (the two differ only if a boundary fell in between).
check() {
  local before after
  before="$(now)"
  adb shell uiautomator dump /sdcard/emt-ui.xml >/dev/null
  adb exec-out cat /sdcard/emt-ui.xml > "$out/$1.xml"
  after="$(now)"
  adb exec-out screencap -p > "$out/$1.png"
  python3 - "$before" "$after" "$out/$1.xml" "$1" <<'PY'
import re, sys
sys.path.insert(0, "../../reference")
import emt_ref
before, after, path, name = float(sys.argv[1]), float(sys.argv[2]), sys.argv[3], sys.argv[4]
ui = open(path, encoding="utf-8", errors="replace").read()
shown = sorted(set(re.findall(r'"(-?\d{4,}@\d{3}\.\d{3})"', ui)))
allowed = {emt_ref.format_stamp(int(t * 1e9), 3) for t in (before, after)}
print(f"{name}: screen shows {shown or 'no stamp'}; reference says {sorted(allowed)} for device UTC {before:.1f}..{after:.1f}")
if not (set(shown) & allowed):
    sys.exit(f"{name}: MISMATCH")
# The face itself is exposed to accessibility as the spoken reading.
spoken = {emt_ref.spoken(int(t % 86400 * 1000 // 86400)) for t in (before, after)}
if not any(s in ui for s in spoken):
    sys.exit(f"{name}: spoken reading {sorted(spoken)} not found")
open(path + ".stamp", "w").write(shown[0])
PY
}

adb install -r -t app/build/outputs/apk/debug/app-debug.apk
adb logcat -c
adb shell am start -W -n com.earthmetrictime.app/.MainActivity >/dev/null
sleep 6
check clock

wait_for_boundary 5
check rollover-1-before
sleep 9
check rollover-2-after
a="$(cat "$out/rollover-1-before.xml.stamp")"; b="$(cat "$out/rollover-2-after.xml.stamp")"
if [ "$a" = "$b" ]; then echo "the reading did not change across the boundary ($a)" >&2; exit 1; fi
echo "boundary crossed on screen: $a -> $b"

crashes="$(adb logcat -d | grep -c 'FATAL EXCEPTION' || true)"
echo "crashes: $crashes"
[ "$crashes" = "0" ]
