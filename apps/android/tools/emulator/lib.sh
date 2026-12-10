# Helpers for the device scripts. Sourced, not run.

# shot <dir> <name>: screenshot plus the reading the device's own UTC clock implies at that moment.
shot() {
  local s; s="$(adb shell date -u +%s.%N | tr -d '\r')"
  adb exec-out screencap -p > "$1/$2.png"
  python3 - "$s" "$2" <<'PY'
import sys
s = float(sys.argv[1]); n = s % 86400
print(f"{sys.argv[2]}: device UTC {s:.1f} -> expected .{int(n * 1000 // 86400):03d} ({n % 86.4:.1f} s into the milliday), unix day {int(s // 86400)}")
PY
}

# Sleep until N seconds before the device's next milliday boundary (default 4).
wait_for_boundary() {
  local s; s="$(adb shell date -u +%s.%N | tr -d '\r')"
  sleep "$(python3 -c "
import sys
s=float('$s'); lead=float('${1:-4}'); left=86.4-(s%86400)%86.4
print(f'{(left-lead) if left>lead+1 else left+86.4-lead:.2f}')")"
}

# tap_text <text>: tap the centre of the on-screen node whose text or description is (or, failing that, contains) it.
tap_text() {
  adb shell uiautomator dump /sdcard/emt-ui.xml >/dev/null 2>&1 || true
  adb exec-out cat /sdcard/emt-ui.xml > /tmp/emt-ui.xml
  local xy
  xy="$(python3 - "$1" <<'PY'
import re, sys
want = sys.argv[1].lower()
best = None  # an exact match beats a substring match
for m in re.finditer(r'<node [^>]*>', open('/tmp/emt-ui.xml', encoding='utf-8', errors='replace').read()):
    n = m.group(0)
    t = (re.search(r' text="([^"]*)"', n) or [None, ''])[1].lower()
    d = (re.search(r' content-desc="([^"]*)"', n) or [None, ''])[1].lower()
    b = re.search(r' bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b:
        continue
    x1, y1, x2, y2 = map(int, b.groups())
    centre = ((x1 + x2) // 2, (y1 + y2) // 2)
    if want in (t, d):
        best = centre
        break
    if best is None and (want in t or want in d):
        best = centre
if best:
    print(*best)
PY
)"
  if [ -z "$xy" ]; then echo "tap_text: '$1' not on screen" >&2; return 1; fi
  adb shell input tap $xy
}
