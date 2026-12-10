#!/usr/bin/env bash
# Set the system clock from an Earth Metric Time stamp FOR REAL, read it back, restore it.
#
# THIS CHANGES THE SYSTEM CLOCK.  It exists for throw-away CI virtual machines and refuses
# to run anywhere else: it needs GITHUB_ACTIONS=true and EMT_ALLOW_CLOCK_SET=throwaway-vm.
# Never run it on a machine you care about; for that, follow the README by hand.
#
# It follows the documented procedure (os/linux/README.md section 2, os/macos/STATUS.md
# step 7): time service off, --dry-run, set, read back with emt and with date, restore,
# time service on.  Linux and macOS.   Usage: clock-set.sh [path-to-emt]
set -u
if [ "${GITHUB_ACTIONS:-}" != true ] || [ "${EMT_ALLOW_CLOCK_SET:-}" != throwaway-vm ]; then
    echo "clock-set.sh: refusing: this is not a throw-away CI machine (see the header of this script)" >&2
    exit 2
fi
EMT=${1:-emt}
OS=$(uname -s)
fail=0
ok()  { echo "ok   $*"; }
bad() { echo "FAIL $*"; fail=$((fail + 1)); }
mono() { python3 -c 'import time; print(time.clock_gettime_ns(time.CLOCK_MONOTONIC))'; }  # unaffected by clock steps
abs() { echo $(( $1 < 0 ? -($1) : $1 )); }

echo "== before"
"$EMT" --version
"$EMT" -p 5; date -u
if [ "$OS" = Linux ]; then
    timedatectl status 2>&1 | sed 's/^/   /'
    for s in systemd-timesyncd chrony chronyd ntp ntpsec; do
        st=$(systemctl is-active "$s" 2>/dev/null || true); [ "$st" = active ] && echo "   active time service: $s"
    done
else
    nt_before=$(sudo systemsetup -getusingnetworktime 2>&1)
    echo "$nt_before" | sed 's/^/   /'
fi

echo "== unprivileged: must fail and change nothing"
out=$("$EMT" --set now 2>&1); code=$?
echo "$out" | sed 's/^/   /'
if [ "$code" = 1 ] && echo "$out" | grep -q "Operation not permitted"; then ok "unprivileged --set: exit 1, EPERM"; else bad "unprivileged --set: exit $code"; fi

echo "== time service off (as the documentation says to do first)"
if [ "$OS" = Linux ]; then
    sudo timedatectl set-ntp false 2>&1 | sed 's/^/   timedatectl set-ntp false: /'
    for s in systemd-timesyncd chrony chronyd; do sudo systemctl stop "$s" 2>/dev/null && echo "   stopped $s"; done
    timedatectl show -p NTP -p NTPSynchronized 2>&1 | sed 's/^/   /'
else
    sudo systemsetup -setusingnetworktime off 2>&1 | sed 's/^/   /'
    sudo systemsetup -getusingnetworktime 2>&1 | sed 's/^/   /'
fi

# the true time from here on is t0 + (monotonic now - m0), whatever we do to the clock
t0=$("$EMT" -f unix-ns); m0=$(mono)

echo "== dry run"
target=$("$EMT" -d +3md -p 5)                # a stamp about 259 s ahead
sudo "$EMT" --set "$target" --dry-run | sed 's/^/   /'
t=$("$EMT" -f unix-ns); m=$(mono)
d=$(abs $(( t - (t0 + m - m0) )))
if [ "$d" -lt 500000000 ]; then ok "dry run changed nothing"; else bad "clock moved $d ns during the dry run"; fi

echo "== set from a stamp: sudo emt --set $target"
target_ns=$("$EMT" -d "$target" -f unix-ns)
out=$(sudo "$EMT" --set "$target" 2>&1); code=$?
t1=$("$EMT" -f unix-ns); m1=$(mono); unix_date=$(date -u +%s)
echo "$out" | sed 's/^/   /'
echo "   emt now reads $("$EMT" -p 5); date -u reads $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
[ "$code" = 0 ] && ok "emt --set exited 0" || bad "emt --set exited $code"
late=$(( t1 - target_ns ))
if [ "$late" -ge 0 ] && [ "$late" -lt 2000000000 ]; then ok "clock reads the target: $((late / 1000000)) ms after $target"; else bad "clock is $late ns from the target"; fi
step=$(( t1 - (t0 + m1 - m0) ))
if [ "$(abs $(( step - 259200000000 )))" -lt 1500000000 ]; then ok "measured step against the monotonic clock: $((step / 1000000)) ms (3 md is 259200 ms, less up to 0.864 s of truncation)"; else bad "measured step $step ns"; fi
if [ "$(abs $(( unix_date - t1 / 1000000000 )))" -le 1 ]; then ok "date(1) agrees with emt after the step"; else bad "date says $unix_date, emt says $((t1 / 1000000000))"; fi

echo "== does the step survive 5 seconds with the time service off?"
python3 -c 'import time; time.sleep(5)'
t=$("$EMT" -f unix-ns); m=$(mono)
drift=$(( t - (t1 + m - m1) ))
if [ "$(abs "$drift")" -lt 500000000 ]; then ok "still stepped after 5 s (moved $((drift / 1000000)) ms)"; else bad "something moved the clock by $((drift / 1000000)) ms within 5 s"; fi

echo "== set from a time alone: sudo emt -s TIME (keeps the date)"
talone=$("$EMT" -d +1md -f time -p 5)
day_before=$("$EMT" -f date)
want_ns=$("$EMT" -d "$talone" -f unix-ns)
out=$(sudo "$EMT" -s "$talone" 2>&1); code=$?
t2=$("$EMT" -f unix-ns)
echo "$out" | sed 's/^/   /'
late=$(( t2 - want_ns ))
if [ "$code" = 0 ] && [ "$late" -ge 0 ] && [ "$late" -lt 2000000000 ]; then ok "clock reads $talone on $day_before ($((late / 1000000)) ms after)"; else bad "time-alone set: exit $code, $late ns from the target"; fi

echo "== restore"
# Undo the offset as a relative step, computed by emt at the moment it sets the clock: an absolute
# target computed here goes stale by however long sudo takes to start (about 0.2 s on a macOS 26
# runner, which once failed the 200 ms bound below).
t=$("$EMT" -f unix-ns); m=$(mono); off=$(( t - (t0 + m - m0) ))
back=$(python3 -c 'import sys; n=-int(sys.argv[1]); print(("+" if n >= 0 else "-") + "%d.%015dd" % divmod(abs(n) * 10**15 // 86400000000000, 10**15))' "$off")
echo "   clock is $((off / 1000000)) ms ahead of the true time; sudo emt --set=$back"
sudo "$EMT" --set="$back" 2>&1 | sed 's/^/   /'
t=$("$EMT" -f unix-ns); m=$(mono)
err=$(( t - (t0 + m - m0) ))
if [ "$(abs "$err")" -lt 200000000 ]; then ok "clock restored from the monotonic clock: within $((err / 1000000)) ms of where it would have been"; else bad "restore is off by $((err / 1000000)) ms"; fi
if [ "$OS" = Linux ]; then
    sudo timedatectl set-ntp true 2>&1 | sed 's/^/   timedatectl set-ntp true: /'
    for s in systemd-timesyncd chrony chronyd; do
        systemctl list-unit-files "$s.service" >/dev/null 2>&1 && sudo systemctl start "$s" 2>/dev/null && echo "   started $s"
    done
else
    # put the machine back on the true time, then leave network time as it was found
    sudo sntp -sS time.apple.com >/tmp/sntp.log 2>&1 && echo "   sntp -sS time.apple.com: ok" || echo "   sntp -sS time.apple.com: failed ($(grep -c Timeout /tmp/sntp.log) timeouts; the restore above stands)"
    case $nt_before in
        *On*) sudo systemsetup -setusingnetworktime on 2>&1 | sed 's/^/   /' ;;
        *) echo "   network time was off before the test; left off" ;;
    esac
    t=$("$EMT" -f unix-ns); m=$(mono)
    echo "   afterwards the clock is $(( (t - (t0 + m - m0)) / 1000000 )) ms from the pre-test timeline"
fi
"$EMT" -p 5; date -u

echo
if [ "$fail" -eq 0 ]; then echo "real clock set: all passed, clock restored"; else echo "real clock set: $fail FAILED"; fi
exit "$fail"
