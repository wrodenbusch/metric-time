#!/usr/bin/env bash
# Tests for libemt_preload.so: the core under sanitizers, then REAL programs run with
# the shim preloaded.  Needs no privileges and changes nothing outside its temp dir.
#
#   SHIM=path/to/libemt_preload.so EMT=path/to/emt tests/run-tests.sh
set -u
cd "$(dirname "$0")/.."
SHIM=${SHIM:-$PWD/build/libemt_preload.so}
EMT=${EMT:-$PWD/../../cli/build/emt}
B=$PWD/build
pass=0 fail=0 skip=0
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
ok()   { pass=$((pass + 1)); }
bad()  { fail=$((fail + 1)); echo "FAIL: $*" >&2; }
skipped() { skip=$((skip + 1)); echo "SKIP: $*"; }
eq()   { if [ "$1" = "$2" ]; then ok; else bad "$3: got '$1' want '$2'"; fi; }
has()  { case $1 in *"$2"*) ok ;; *) bad "$3: '$2' not in: $1" ;; esac; }
hasnt(){ case $1 in *"$2"*) bad "$3: '$2' unexpectedly in: $1" ;; *) ok ;; esac; }

T=1796906937                      # 2026-12-10T12:48:57Z
export TZ=America/Chicago         # a zone that is not UTC, so that mistakes show
STAMP5=$($EMT -d unix:$T -p 5)    # 2026@346.53399, computed by the emt tool, not by the shim
STAMP3=$($EMT -d unix:$T -p 3)
DATE=$($EMT -d unix:$T -f date)
TIME3=$($EMT -d unix:$T -f time)
TIME5=$($EMT -d unix:$T -f time -p 5)
eq "$STAMP5" "2026@346.53399" "reference stamp"

on()  { EMT_PRELOAD=1 LD_PRELOAD=$SHIM "$@"; }
off() { LD_PRELOAD=$SHIM "$@"; }

echo "== core (ASan + UBSan)"
if "$B/test_core"; then ok; else bad "test_core"; fi

echo "== a plain C program"
eq "$(on "$B/probe" strftime '%Y-%m-%d %H:%M:%S' $T local)" "14:$STAMP5" "strftime local"
eq "$(on "$B/probe" strftime '%Y-%m-%d %H:%M:%S' $T utc)" "14:$STAMP5" "strftime utc"
eq "$(on "$B/probe" strftime '%Y-%m-%d %H:%M:%S' $T naive)" "14:$STAMP5" "strftime hand-built tm"
eq "$(TZ=Asia/Kolkata on "$B/probe" strftime '%c' $T local)" "14:$STAMP5" "strftime in a half-hour zone"
eq "$(on "$B/probe" strftime '%H:%M' $T)" "6:$TIME3" "strftime time only"
eq "$(on "$B/probe" strftime '%F' $T)" "8:$DATE" "strftime date only"
eq "$(on "$B/probe" strftime '%a' $T)" "3:Thu" "a lone component is left alone"
eq "$(on "$B/probe" strftime '%F %T' $T local 14)" "0:" "too small a buffer returns 0"
eq "$(on "$B/probe" strftime '%F %T' $T local 15)" "14:$STAMP5" "exactly fitting buffer"
eq "$(on "$B/probe" wcsftime '%Y-%m-%d %H:%M:%S' $T)" "14:$STAMP5" "wcsftime"
eq "$(on "$B/probe" ctime $T)" "Thu $STAMP5      " "ctime"
eq "$(on "$B/probe" ctime_r $T)" "Thu $STAMP5      " "ctime_r"
eq "$(on "$B/probe" asctime $T)" "Thu $STAMP5      " "asctime"
eq "$(on "$B/probe" chop $T)" "[Thu $STAMP5      ] [$STAMP3]" "fixed-offset users of ctime keep working"
eq "$(off "$B/probe" strftime '%Y-%m-%d %H:%M:%S' $T)" "19:2026-12-10 06:48:57" "preloaded but not enabled: untouched"
eq "$(off "$B/probe" ctime $T)" "Thu Dec 10 06:48:57 2026" "ctime untouched when not enabled"
eq "$(EMT_PRELOAD=0 LD_PRELOAD=$SHIM "$B/probe" strftime '%F' $T)" "10:2026-12-10" "EMT_PRELOAD=0 is off"
eq "$(EMT_PRELOAD_SKIP=probe on "$B/probe" strftime '%F' $T)" "10:2026-12-10" "EMT_PRELOAD_SKIP names a program to leave alone"
eq "$(EMT_PRELOAD_PRECISION=9 on "$B/probe" strftime '%F %T' $T)" "18:$($EMT -d unix:$T -p 9)" "EMT_PRELOAD_PRECISION"

echo "== unmodified real programs"
if command -v python3 >/dev/null; then
    eq "$(on python3 -c "import time; print(time.strftime('%Y-%m-%d %H:%M:%S', time.localtime($T)))")" "$STAMP5" "python time.strftime"
    eq "$(on python3 -c "import datetime; print(datetime.datetime.fromtimestamp($T).strftime('%c'))")" "$STAMP5" "python naive datetime.strftime"
    eq "$(on python3 -c "import datetime; print(datetime.datetime.fromtimestamp($T).strftime('%H:%M'))")" "$TIME3" "python time only"
    out=$(on python3 -c "
import logging, time
logging.Formatter.converter = lambda *a: time.localtime($T)
logging.basicConfig(format='%(asctime)s %(message)s')
logging.warning('disk nearly full')" 2>&1)
    has "$out" "$STAMP5" "python logging timestamps (default format)"
    has "$out" "disk nearly full" "python logging message intact"
    eq "$(off python3 -c "import time; print(time.strftime('%Y-%m-%d %H:%M:%S', time.localtime($T)))")" "2026-12-10 06:48:57" "python untouched when not enabled"
else skipped "python3 not installed"; fi
if command -v perl >/dev/null; then
    eq "$(on perl -MPOSIX -e "print strftime('[%d/%b/%Y:%H:%M:%S %z]', localtime($T))")" "[$STAMP5]" "perl POSIX::strftime (web-log format)"
else skipped "perl not installed"; fi
eq "$(on bash -c "printf '%(%F %T)T' $T")" "$STAMP5" "bash printf %()T"
eq "$(on bash -c "printf '%(%H:%M)T' $T")" "$TIME3" "bash printf time only"
if command -v gawk >/dev/null; then
    eq "$(on gawk "BEGIN { print strftime(\"%Y-%m-%d %H:%M:%S\", $T) }")" "$STAMP5" "gawk strftime()"
else skipped "gawk not installed"; fi
if command -v git >/dev/null; then
    (cd "$tmp" && git init -q repo && cd repo &&
     GIT_AUTHOR_DATE="@$T +0000" GIT_COMMITTER_DATE="@$T +0000" git -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m x) 2>/dev/null
    eq "$(cd "$tmp/repo" && on git log -1 --date=format:'%Y-%m-%d %H:%M:%S' --format=%ad)" "$STAMP5" "git log --date=format:"
    hasnt "$(cd "$tmp/repo" && on git log -1 --date=iso --format=%ad)" "@" "git's built-in date formats are NOT reached (it formats them itself)"
else skipped "git not installed"; fi
if command -v tmux >/dev/null; then
    sock="emt-preload-test-$$"
    on tmux -L "$sock" -f /dev/null new-session -d -s t 2>/dev/null
    out=$(on tmux -L "$sock" display-message -p '%Y-%m-%d %H:%M' 2>/dev/null)
    tmux -L "$sock" kill-server 2>/dev/null
    case $out in [0-9][0-9][0-9][0-9]@[0-9][0-9][0-9].[0-9][0-9][0-9]) ok ;; *) bad "tmux strftime in formats: '$out'" ;; esac
else skipped "tmux not installed"; fi

echo "== what the strftime hook does NOT reach (asserted, so the README stays true)"
hasnt "$(on date -d @$T)" "@" "GNU date is skipped by default (it has its own strftime)"
hasnt "$(on ls -l --time-style=long-iso /etc/hostname)" "@3" "GNU ls is skipped by default"
hasnt "$(on python3 -c "import time; print(time.ctime($T))")" "@" "python time.ctime formats the string itself"
hasnt "$(on perl -e "print scalar localtime($T)")" "@" "perl's scalar localtime formats the string itself"
if [ -x "$B/probe_cxx" ]; then
    eq "$(on "$B/probe_cxx" $T)" "2026-12-10 06:48:57" "C++ std::put_time asks for one field at a time, so it is left alone"
else skipped "no C++ compiler: std::put_time not tried"; fi
if command -v busybox >/dev/null && file -L "$(command -v busybox)" 2>/dev/null | grep -q 'statically linked'; then
    hasnt "$(on busybox date -d @$T 2>/dev/null)" "@" "a statically linked program ignores LD_PRELOAD"
else skipped "no static busybox to demonstrate with"; fi

echo "== the tm_zone hook (EMT_PRELOAD_ZONE=1): programs that format time themselves"
touch -d "@$T" "$tmp/file"
zone() { EMT_PRELOAD_ZONE=1 LD_PRELOAD=$SHIM "$@"; }
has "$(zone ls -l --time-style=+%Z "$tmp/file")" " $STAMP3 $tmp/file" "ls -l shows the file time as a stamp"
has "$(TIME_STYLE=+%Z zone ls -l "$tmp/file")" " $STAMP3 " "ls -l via TIME_STYLE"
eq "$(zone date -d @$T +%Z)" "$STAMP3" "date +%Z"
eq "$(zone date -u -d @$T +%Z)" "$STAMP3" "date -u +%Z"
eq "$(EMT_PRELOAD_PRECISION=5 zone date -d @$T +%Z)" "$STAMP5" "zone hook precision"
eq "$(zone date -d @$T '+%Y-%m-%d')" "2026-12-10" "the zone hook changes nothing but the zone text"
has "$(LD_PRELOAD=$SHIM ls -l --time-style=+%Z "$tmp/file")" " CST " "zone hook off: the real abbreviation"
n=$(for i in $(seq 1 40); do touch -d "@$((T + i * 86400))" "$tmp/f$i"; done; zone ls -l --time-style=+%Z "$tmp"/f* | grep -c '@')
eq "$n" 41 "every one of 41 files gets its own stamp"
want=$($EMT -d unix:$((T + 40 * 86400)) -p 3)
has "$(zone ls -l --time-style=+%Z "$tmp/f40")" " $want " "and it is the right one"

echo
echo "preload tests: $pass passed, $fail failed, $skip skipped"
[ "$fail" -eq 0 ]
