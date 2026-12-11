#!/usr/bin/env bash
# os/macos/STATUS.md step 8, automated for a throw-away CI Mac: load the example launchd
# agent with a time two millidays ahead, wait, and check when the job ran.
# The job is changed from logger(1) to one that records the instant, so the delay can be measured.
#   launchd.sh /absolute/path/to/emt
set -u
EMT=$1
LABEL=org.earthmetrictime.example-daily
SRC=$(cd "$(dirname "$0")/.." && pwd)/launchd/$LABEL.plist
DST=$HOME/Library/LaunchAgents/$LABEL.plist
fail=0
ok()  { echo "ok   $*"; }
bad() { echo "FAIL $*"; fail=$((fail + 1)); }

plutil -lint "$SRC" && ok "plutil -lint accepts the shipped plist" || bad "plutil -lint"
target=$("$EMT" -d +2md -f time -p 6)
target_ns=$("$EMT" -d "$target" -f unix-ns)
mkdir -p "$HOME/Library/LaunchAgents"
rm -f /tmp/emt-launchd-fired
python3 - "$SRC" "$DST" "$EMT" "$target" <<'PY'
import plistlib, sys
src, dst, emt, target = sys.argv[1:]
d = plistlib.load(open(src, "rb"))
a = d["ProgramArguments"]
assert a[1:5] == ["at", "--wait", "250emt", "--"], a
d["ProgramArguments"] = [emt, "at", "--wait", target, "--", "/bin/sh", "-c", f"'{emt}' -f unix-ns >> /tmp/emt-launchd-fired"]
plistlib.dump(d, open(dst, "wb"))
PY
plutil -lint "$DST"
dom=gui/$(id -u)
if ! launchctl bootstrap "$dom" "$DST" 2>/tmp/bootstrap.err; then
    echo "   bootstrap into $dom failed: $(cat /tmp/bootstrap.err); trying user/$(id -u)"
    dom=user/$(id -u)
    launchctl bootstrap "$dom" "$DST" || bad "launchctl bootstrap failed in both domains"
fi
ok "agent loaded into $dom; it will run its job at $target"
# Right after bootstrap launchd may still report "state = xpcproxy" (the process is being
# spawned; seen on macos-26): give it up to 10 s to reach "running".
for i in 1 2 3 4 5 6 7 8 9 10; do
    st=$(launchctl print "$dom/$LABEL" | grep -E '^\s*state ' | head -1)
    case $st in *running*) break ;; esac
    python3 -c 'import time; time.sleep(1)'
done
launchctl print "$dom/$LABEL" | grep -E '^\s*(state|pid|runs|last exit code) ' | sed 's/^/   /'
case $st in *running*) ok "state = running after ${i} check(s) (waiting inside emt at --wait)" ;; *) bad "agent is not running: $st" ;; esac

"$EMT" at --wait "$target+0.25md" -- true          # one blocking wait: until ~21 s after the instant

if [ -s /tmp/emt-launchd-fired ]; then
    n=$(wc -l < /tmp/emt-launchd-fired | tr -d ' ')
    late_ms=$(( ($(head -1 /tmp/emt-launchd-fired) - target_ns) / 1000000 ))
    [ "$n" = 1 ] && ok "the job ran exactly once" || bad "the job ran $n times"
    if [ "$late_ms" -ge 0 ] && [ "$late_ms" -lt 3000 ]; then ok "it ran ${late_ms} ms after $target (never early)"; else bad "it ran ${late_ms} ms from the target"; fi
else
    bad "the job did not run"
    cat /tmp/$LABEL.err 2>/dev/null | tail -5
fi
launchctl print "$dom/$LABEL" | grep -E '^\s*(state|pid|runs|last exit code) ' | sed 's/^/   /'
case $(launchctl print "$dom/$LABEL" | grep -E '^\s*state ') in *running*) ok "KeepAlive started the next wait (for tomorrow)" ;; *) echo "   note: not running right now (launchd throttles restarts for 10 s)" ;; esac

launchctl bootout "$dom/$LABEL" && ok "bootout" || bad "bootout"
rm -f "$DST"
launchctl print "$dom/$LABEL" >/dev/null 2>&1 && bad "agent still known to launchd" || ok "agent is gone"
echo
if [ "$fail" -eq 0 ]; then echo "launchd agent: all passed"; else echo "launchd agent: $fail FAILED"; fi
exit "$fail"
