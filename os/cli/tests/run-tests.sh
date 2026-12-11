#!/usr/bin/env bash
# Tests for the emt command-line tool.  Runs real commands; needs no privileges.
#
#   EMT=path/to/emt tests/run-tests.sh
#
# SAFETY: this script never changes the system clock.  The real clock-setting path
# is exercised only to assert that it fails with a permission error, only when the
# process is provably unprivileged, and only with the target "now".
set -u
cd "$(dirname "$0")/.."
EMT=${EMT:-build/emt}
case $EMT in /*) ;; *) EMT=$PWD/$EMT ;; esac
VECTORS=${VECTORS:-../../vectors/vectors.json}
pass=0 fail=0 skip=0
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

ok()   { pass=$((pass + 1)); }
bad()  { fail=$((fail + 1)); echo "FAIL: $*" >&2; }
skipped() { skip=$((skip + 1)); echo "SKIP: $*"; }
eq()   { if [ "$1" = "$2" ]; then ok; else bad "$3: got '$1' want '$2'"; fi; }
has()  { case $1 in *"$2"*) ok ;; *) bad "$3: '$2' not in output: $1" ;; esac; }
rc()   { local want=$1 what=$2; shift 2; "$@" >/dev/null 2>&1; local got=$?; if [ $got -eq "$want" ]; then ok; else bad "$what: exit $got, want $want"; fi; }

echo "== conversions"
eq "$($EMT -d 2026-12-10T12:48:57.6Z)" "2026@346.534" "ISO -> stamp"
eq "$($EMT -d 2026-12-10T06:48:57.6-06:00)" "2026@346.534" "ISO with offset -> stamp"
eq "$($EMT -d '2026-12-10 12:48:57.6 +0000')" "2026@346.534" "ls/git style ISO -> stamp"
eq "$($EMT -d 2026-12-10)" "2026@346.000" "ISO date -> stamp"
eq "$($EMT -I -d 2026@346.534)" "2026-12-10T12:48:57Z" "stamp -> ISO"
eq "$($EMT -I -p 3 -d 2026@346.53412)" "2026-12-10T12:49:07.968Z" "stamp -> ISO ms"
eq "$($EMT -d 2027-01-01 -f date)" "2026@368" "1 January 2027 is in week-year 2026"
eq "$($EMT -d 2026@346.53412 -p 5)" "2026@346.53412" "precision 5"
eq "$($EMT -d 2026@346.53412 -f time -p 5)" "534.12emt" "time alone"
eq "$($EMT -d 2026@346.53412 -f clock)" ".534" "clock face"
eq "$($EMT -d 2026@346.53412 -f short)" "@346.534" "short stamp"
eq "$($EMT -d 2026@346.53412 -f mjd -p 5)" "mjd61384.53412" "mjd"
eq "$($EMT -d mjd61384.534)" "2026@346.534" "mjd input"
eq "$($EMT -d 'MJD 61384.534')" "2026@346.534" "MJD prose input"
eq "$($EMT -d 2026emt346.534 -f url)" "2026%40346.534" "restricted in, url out"
eq "$($EMT -d 2026%40346.534 -f restricted)" "2026emt346.534" "url in, restricted out"
eq "$($EMT -d unix:1796906937.6)" "2026@346.534" "unix input"
eq "$($EMT -d 2026@346.534 -f unix -p 1)" "1796906937.6" "unix output"
eq "$($EMT -d 2026@346.534 -f unix-ns)" "1796906937600000000" "unix-ns output"
eq "$($EMT -d unix:-1.5 -I -p 1)" "1969-12-31T23:59:58.5Z" "negative unix floors"
eq "$($EMT --date=unix:-0.25 -f unix -p 3)" "-0.250" "negative unix output is a signed decimal"
eq "$($EMT -d unix:-1.5 -f unix -p 1)" "-1.5" "negative unix output, whole seconds"
eq "$($EMT -d unix:-1 -f unix -p 3)" "-1.000" "negative unix output, no fraction"
eq "$($EMT -d unix:-1 -f unix)" "-1" "negative unix output, precision 0"
eq "$($EMT -d unix:-0.000000001 -f unix -p 3)" "-0.001" "negative unix output truncates toward the past"
eq "$($EMT -d 2026@346+7d -f date)" "2026@353" "plus a duration"
eq "$($EMT -d 2026@346.5-500md -p 1)" "2026@346.0" "minus a duration"
eq "$($EMT -d -0044@100.25 -I)" "-0044-04-11T06:00:00Z" "negative week-year"
eq "$($EMT -d 19859@115.762)" "19859@115.762" "beyond int64 nanoseconds"
rc 1 "unix-ns beyond int64 fails" $EMT -d 19859@115.762 -f unix-ns
eq "$($EMT -d 2026@346.53412 +'%A, day %D of %Y, %T; week %W, quarter %Q; %G days; %I')" \
   "Thursday, day 346 of 2026, 534emt; week 49, quarter 3; 371 days; 2026-12-10T12:49:07Z" "template"
eq "$($EMT -d 2026@346.534 -f json | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["week_year"], d["day"], d["unix_ns"], d["iso8601"])')" \
   "2026 346 1796906937600000000 2026-12-10T12:48:57.600000000Z" "json is valid JSON"
eq "$(TZ=America/Chicago $EMT -l -d '2026-12-10 06:48:57.6')" "2026@346.534" "--local reads local time"
eq "$(TZ=America/Chicago $EMT -l -I -d 2026@346.534)" "2026-12-10T06:48:57-06:00" "--local prints the offset"
eq "$(TZ=America/Chicago $EMT -l -I -d 2026@180.5)" "2026-06-27T07:00:00-05:00" "--local in summer time"
eq "$(TZ=Asia/Kolkata $EMT -l -I -d 2026@346.534)" "2026-12-10T18:18:57+05:30" "--local half-hour zone"
eq "$(TZ=America/Chicago $EMT -d '2026-12-10 12:48:57.6')" "2026@346.534" "zoneless input is UTC by default, whatever TZ says"
now=$($EMT -f date); today=$($EMT -d 500emt -f date)
eq "$today" "$now" "a time alone means today"
has "$($EMT)" "@" "prints now"

eq "$($EMT -d 534emt --say)" "five thirty-four E M T" "--say"
eq "$($EMT -d 2026@346.505 -f spoken)" "five oh five E M T" "--form spoken"
eq "$($EMT -d 041emt +'%T: %v')" "041emt: zero forty-one E M T" "template %v"
eq "$($EMT add 2026@346.534 62.5md)" "2026@346.596" "add"
eq "$($EMT add -p 5 2026@346.534 7d -- -500md 10ud)" "2026@353.03401" "add several, with a negative one"
eq "$($EMT add -f date -- -0044@100 1d)" "-0044@101" "add to a negative week-year"
rc 2 "add rejects a non-duration" $EMT add 2026@346 5
rc 2 "add rejects a leading zero" $EMT add 2026@346 05md
rc 2 "add needs a duration" $EMT add 2026@346
rc 1 "add reports a duration beyond 64-bit nanoseconds" $EMT add 2026@346 9999999d
# the earliest-instant rule: 14 digits carry a nanosecond exactly, both ways
eq "$($EMT -d unix:1796947199.999999999 -p 14)" "2026@346.99999999999998" "nanosecond -> 14 digits"
eq "$($EMT -d 2026@346.99999999999998 -f unix-ns)" "1796947199999999999" "14 digits -> the same nanosecond"
eq "$($EMT -d 2026@346.999999999999 -f unix-ns)" "1796947199999999914" "12 digits -> earliest nanosecond of the interval"
eq "$($EMT -d mjd-1.000000000001 -f unix-ns)" "-3506803200000000086" "the same for a negative day count"

echo "== rejects"
for bad_in in '@346.534' '2025@364' '2026@371' '2026@346.' '02026@346' '-0000@000' 'mjd-0' '534' '2026-13-01' \
              '2026-02-30' '2026-12-10T24:00:00Z' '2026-12-10T12:00:60Z' '2026-12-10T12:00:00+25:00' 'yesterday' \
              '1000000000@000' 'unix:' '2026@346.534 ' '+2026@346'; do
    rc 2 "reject '$bad_in'" $EMT -d "$bad_in"
done
rc 2 "bad form" $EMT -f nope
rc 2 "bad precision" $EMT -p 19
rc 2 "time form precision below 3" $EMT -f time -p 2
rc 2 "bad template directive" $EMT '+%z'
rc 2 "stray argument" $EMT 2026@346
rc 2 "--dry-run without --set" $EMT -n
has "$($EMT -d @346.534 2>&1)" "never parsed" "short stamp explains itself"

echo "== stamps are not e-mail addresses (SPEC section 4)"
# the tool's own classifiers: a stamp is an instant, and the stream filter never touches one
for s in 2026@346.534 2026@046.534 2026@100.5; do
    rc 0 "$s is accepted as an instant" $EMT -d "$s"
    eq "$(printf 'mail user@example.org at %s ok\n' "$s" | $EMT filter --assume-utc)" "mail user@example.org at $s ok" "filter leaves $s and addresses alone"
done
rc 2 "an e-mail address is not an instant" $EMT -d user@example.org
rc 2 "user@host is not an instant" $EMT -d 2026@host
has "$($EMT -d 2026@046.534 -f url)" "2026%40046.534" "the URL form escapes the @"

echo "== set (dry run)"
out=$($EMT --set 2026@346.534 --dry-run); eq $? 0 "dry run exits 0"
has "$out" "tv_sec = 1796906937, tv_nsec = 600000000" "dry run prints the exact timespec"
has "$out" "2026@346.53400" "dry run prints the stamp"
has "$out" "2026-12-10T12:48:57.600000000Z" "dry run prints ISO"
has "$out" "nothing was changed" "dry run says nothing changed"
out=$($EMT -s 250emt -n)
has "$out" "$($EMT -f date).25000" "a time alone keeps today's date"
has "$out" "tv_nsec = 0})" "250emt is a whole second"
rc 1 "refuses instants the clock cannot hold" $EMT -s 9999@000 -n
rc 1 "refuses to set before 1970" $EMT -s 1969@100 -n
rc 2 "set rejects garbage" $EMT -s garbage -n

echo "== set (real path must fail cleanly without privilege)"
# Linux: no capability at all.  Elsewhere (macOS, BSD) there are no capabilities: not being root is the test.
if [ -r /proc/self/status ]; then capeff=$(awk '/^CapEff:/ {print $2}' /proc/self/status); else capeff=0000000000000000; fi
if [ "$(id -u)" != 0 ] && [ "$capeff" = 0000000000000000 ]; then
    # Target is "now": even if every safeguard above were wrong, the step would be ~0.
    before=$(date +%s)
    out=$($EMT --set now 2>&1); code=$?
    after=$(date +%s)
    eq "$code" 1 "unprivileged set exits 1"
    has "$out" "cannot set the system clock: Operation not permitted" "unprivileged set reports EPERM"
    has "$out" "Nothing was changed" "unprivileged set says nothing changed"
    if [ $((after - before)) -ge 0 ] && [ $((after - before)) -le 5 ]; then ok; else bad "clock moved during the test"; fi
else
    skipped "real set path: this process is privileged (uid $(id -u), CapEff $capeff); refusing to call clock_settime"
fi

echo "== cal"
cal=$($EMT cal --color=never 2026)
eq "$(printf '%s\n' "$cal" | grep -c '^Q[13]  ')" 2 "two rows of quarters"
has "$cal" "Q1  (days 000-090)                  Q2  (days 091-181)" "quarters are labelled Q1-Q4"
has "$cal" " 1 000 001" "weeks are numbered from 1"
has "$cal" "Leap week" "long year shows the leap week"
days=$(printf '%s\n' "$cal" | grep -E '^ ?[0-9]+ ' | sed 's/\[/ /g; s/\]/ /g' | tr -s ' ' '\n' | grep -E '^[0-9]{3}$' | sort -u | wc -l | tr -d ' ')
eq "$days" 371 "2026 shows days 000-370 exactly once each"
cal=$($EMT cal -1 --color=never 2027)
case $cal in *"Leap week"*) bad "short year must not show a leap week" ;; *) ok ;; esac
days=$(printf '%s\n' "$cal" | grep -E '^ ?[0-9]+ ' | tr -s ' ' '\n' | grep -E '^[0-9]{3}$' | sort -u | wc -l | tr -d ' ')
eq "$days" 364 "2027 shows days 000-363"
has "$($EMT cal -g 2027)" "2027-01-04   1 000" "week 1 of 2027 starts on Monday 2027-01-04"
has "$($EMT cal -g 2026)" "2026-12-28  53 364" "leap week (week 53) of 2026 starts 2026-12-28"
has "$($EMT cal --color=never)" "Today is $($EMT -f date): $($EMT -f words-display)." "cal names today with the labels"
has "$($EMT cal --color=always)" $'\033[7m' "today is highlighted"
has "$($EMT cal --color=never)" "[$($EMT +%D)" "today is bracketed without colour"
rc 2 "cal rejects a non-number" $EMT cal twenty
rc 1 "cal rejects an out-of-range year" $EMT cal 1000000000

echo "== explain / is / diff"
out=$($EMT explain 2026@346.534)
has "$out" "346: Thursday, week 50, Q4 (week 11 of the quarter's 13)" "explain shows the 1-based labels"
has "$out" "weekday 3, week 49, quarter 3" "explain still shows the 0-based arithmetic fields, labelled"
has "$out" "quarter  the 11th Thursday of Q4 2026" "explain: the quarter form"
has "$out" "season   the 11th Thursday of Fall 2026" "explain: the season form"
has "$out" "year     the 50th Thursday of 2026" "explain: the year form"
has "$out" "week     Thursday of week 50, 2026" "explain: the week form"
has "$out" "day      2026 day 346" "explain: the day form"
has "$($EMT explain 2026@366)" "quarter  leap Wednesday 2026" "explain: the leap-week form"
has "$out" "up to, not including, 2026@346.535" "explain interval"
has "$out" "2026-12-10T12:48:57.600000000Z" "explain ISO"
has "$($EMT explain unix:-0.25)" "Unix       -0.250000000 s" "explain negative unix"
has "$out" "mjd61384.53400" "explain mjd"
has "$($EMT explain 2027-01-01)" "in the leap week" "explain leap week"
has "$($EMT explain)" "week-year" "explain now"
rc 0 "is day list" $EMT is -d 2026@346 day=0,346 weekday=3 week=49 quarter=3 long-year week-year=2026
rc 1 "is false" $EMT is -d 2026@346 day=0
rc 0 "is range" $EMT is -d 2026@368 day=364-370 leap-week quarter=4
rc 1 "is leap-week false" $EMT is -d 2026@346 leap-week
rc 0 "is: 1-based labels" $EMT is -d 2026@346 iso-week=50 iso-weekday=4 quarter-number=4 week-of-quarter=11
rc 1 "is: quarter-number never matches in the leap week" $EMT is -d 2026@366 quarter-number=1-4
rc 1 "is: week-of-quarter never matches in the leap week" $EMT is -d 2026@366 week-of-quarter=1-13

echo "== dates in words and recurrences"
eq "$($EMT -d 2026@346.534 --words)" "the 11th Thursday of Q4 2026" "--words"
eq "$($EMT -d 2026@346 -f words-display)" "Thursday · week 50 · Q4" "words-display"
eq "$($EMT -d 2026@094 -f words-season)" "the 1st Thursday of Spring 2026" "words-season"
eq "$($EMT -d 2026@366 -f words-quarter)" "leap Wednesday 2026" "words in the leap week"
eq "$($EMT -d 'the 11th Thursday of Autumn 2026' -f date)" "2026@346" "Autumn is read as well as Fall"
eq "$($EMT -d 'Thursday of week 50, 2026+500md')" "2026@346.500" "words take a +DURATION"
has "$($EMT -d 'leap Thursday 2025' 2>&1)" "no leap week" "words: no such day"
eq "$($EMT -d 2026@346 +'%V %i %q %k|%P')" "50 4 4 11|Thursday · week 50 · Q4" "template labels"
eq "$($EMT -d 2026@346 -f json | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["iso_week"], d["quarter_number"], d["week_of_quarter"], d["weekday_name"])')" \
   "50 4 11 Thursday" "json labels"
eq "$($EMT -d 2026@366 -f json | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["quarter_number"], d["week_of_quarter"])')" \
   "None None" "json: no quarter in the leap week"
eq "$($EMT next -d 2026@346 third Monday of the quarter)" "2027@014  the 3rd Monday of Q1 2027" "next, unquoted"
eq "$($EMT next -d 2026@346 -n 4 'every 3rd Monday of the quarter' | cut -c1-8 | tr '\n' ' ')" \
   "2027@014 2027@105 2027@196 2027@287 " "every third Monday: the same day numbers each year"
eq "$($EMT next -d 2026@346 'last Friday of the quarter')" "2026@361  the 13th Friday of Q4 2026" "next: last"
eq "$($EMT next -d 2027@014 'third Monday of the quarter' | cut -c1-8)" "2027@105" "next is strictly after"
rc 2 "next: wrong ordinal suffix" $EMT next '3th Monday of the quarter'

echo "== draft 7: dd and cd, durations in words, moons"
eq "$($EMT add 2026@346.534 2cd)" "2026@346.554" "add 2cd"
eq "$($EMT add 2026@346.534 1dd -- -1cd)" "2026@346.624" "add 1dd and -1cd"
eq "$($EMT add 2026@346.534 '2 centi' '1 deciday')" "2026@346.654" "add durations in words"
rc 2 "add: plural never with 1" $EMT add 2026@346 '1 decidays'
eq "$($EMT diff -u cd 2026@346 2026@346.021)" "2.100cd" "diff -u cd"
eq "$($EMT diff -w 2026@346 2026@346.021)" "2 centi" "diff -w: 30 minutes-ish is 2 centi"
eq "$($EMT diff --formal 2026@346 2026@347.5)" "1 day" "diff --formal: auto picks days"
eq "$($EMT diff --formal -p 1 2026@346 2026@347.5)" "1.5 days" "diff --formal -p 1"
rc 2 "diff: -u auto needs words" $EMT diff -u auto 2026@346 2026@347
eq "$($EMT -d 2026@346 -f words-moon)" "moon 13, day 11, 2026" "words-moon"
eq "$($EMT -d 2026@366 -f words-moon)" "leap Wednesday 2026" "words-moon in the leap week"
eq "$($EMT -d 'moon 4, day 11, 2026' -f date)" "2026@094" "a moon date is read"
rc 2 "moon 14 does not exist" $EMT -d 'moon 14, day 1, 2026'
rc 0 "is: moon and day-of-moon" $EMT is -d 2026@346 moon=13 day-of-moon=11
rc 1 "is: no moon in the leap week" $EMT is -d 2026@366 moon=1-13
has "$($EMT explain 2026@346.534)" "moon 13, day 11, 2026" "explain shows the moon form"
rc 2 "next: fourteenth is not a week of a quarter" $EMT next '14th Monday of the quarter'
rc 2 "next: lower-case weekday is not a reference phrasing" $EMT next 'third monday of the quarter'
rc 2 "next: of the year is not offered" $EMT next 'third Monday of the year'
rc 2 "next: count out of range" $EMT next -n 0 'third Monday of the quarter'

rc 2 "is unknown" $EMT is tuesday
eq "$($EMT diff 2026@000 2026@346.5)" "346.500d" "diff"
eq "$($EMT diff -u md -p 1 2026@346.5 2026@346.4375)" "-62.5md" "diff negative millidays"
eq "$($EMT diff 0000@000 0001@000)" "364.000d" "diff outside int64 range"
eq "$($EMT diff -u d -p 3 unix:0 unix:9223372036.854775807)" "106751.991d" "diff up to INT64_MAX ns"
eq "$($EMT diff -u d -p 3 unix:0 unix:-9223372036.854775808)" "-106751.991d" "diff down to INT64_MIN ns"
rc 1 "diff one ns beyond INT64_MAX fails" $EMT diff unix:-0.000000001 unix:9223372036.854775807

echo "== filter"
eq "$(printf 'a 2026-12-10T12:48:57.6Z b\n' | $EMT filter)" "a 2026@346.53400 b" "filter Z"
eq "$(printf '2026-12-10 06:48:57 -0600|2026-12-10T12:48+00:00\n' | $EMT filter)" "2026@346.53399|2026@346.533" "filter offsets"
eq "$(printf 'x 2026-12-10 12:48:57 y\n' | $EMT filter)" "x 2026-12-10 12:48:57 y" "filter leaves zoneless alone"
eq "$(printf 'x 2026-12-10 12:48:57 y\n' | $EMT filter --assume-utc -p 3)" "x 2026@346.533 y" "filter --assume-utc"
eq "$(printf 'id 12026-12-10T12:48:57Z, v2026-12-10T12:48:57Zx, 2026-13-40T12:48:57Z\n' | $EMT filter)" \
   "id 12026-12-10T12:48:57Z, v2026-12-10T12:48:57Zx, 2026-13-40T12:48:57Z" "filter leaves look-alikes alone"
eq "$(printf 'no newline 2026-12-10T12:00:00Z' | $EMT filter -p 1)" "no newline 2026@346.5" "filter without trailing newline"
if ls --time-style=+%s / >/dev/null 2>&1; then
    touch -d '2026-12-10T12:48:57.6Z' "$tmp/f"
    has "$(ls -l --time-style=+%FT%T%z "$tmp/f" | $EMT filter -p 3)" "2026@346.533 " "ls -l through the filter"
else
    skipped "this ls has no --time-style (BSD ls): 'ls -l | emt filter' not run"
fi

echo "== timer (verified with systemd-analyze calendar)"
if command -v systemd-analyze >/dev/null 2>&1; then
    # every line emt produces must be accepted by systemd, and the instants systemd says it
    # will fire at must satisfy the EMT schedule when converted back with emt itself
    check_schedule() { # description, emt-is condition or '', template, expected template output, schedule words...
        local desc=$1 cond=$2 tmpl=$3 want=$4; shift 4
        local lines n=0
        lines=$($EMT timer --oncalendar "$@") || { bad "$desc: emt timer failed"; return; }
        while IFS= read -r spec; do
            local res
            res=$(TZ=UTC systemd-analyze calendar --iterations=3 "$spec" 2>&1) || { bad "$desc: systemd rejects '$spec': $res"; continue; }
            while IFS= read -r when; do
                [ "$when" = never ] && continue   # a listed date earlier today
                # "Mon 2027-01-04 00:00:00 UTC" -> ISO
                local isoish=${when#* }; isoish=${isoish% UTC}
                local stamp; stamp=$($EMT -d "${isoish/ /T}Z" "+$tmpl")
                if [ "$stamp" = "$want" ]; then ok; else bad "$desc: '$spec' fires at $when = $stamp, want $want"; fi
                if [ -n "$cond" ]; then rc 0 "$desc: '$spec' at $when satisfies $cond" $EMT is -d "${isoish/ /T}Z" $cond; fi
                n=$((n + 1))
            done < <(printf '%s\n' "$res" | sed -n 's/^ *\(Next elapse\|Iteration #[0-9]*\): //p')
        done <<<"$lines"
        [ $n -gt 0 ] || bad "$desc: no firings were checked"
    }
    check_schedule "daily 250emt" "" "%5T" "250.00emt" every day at 250emt
    # systemd-analyze prints elapse times to the second only, so check the milliday here
    # and the fraction in the normalised form
    check_schedule "daily 534.12emt" "" "%T" "534emt" every day at 534.12emt
    has "$(systemd-analyze calendar "$($EMT timer --oncalendar every day at 534.12emt)" 2>&1 | head -2)" "12:49:07.968" "systemd keeps the fraction of a second"
    check_schedule "weekly" "weekday=3" "%T" "500emt" every week on day 3 at 500emt
    check_schedule "day 0 of every week-year" "day=0" "%D %T" "000 000emt" day 0 of every week-year
    check_schedule "day 100 of every week-year" "day=100" "%D %T" "100 250emt" day 100 of every week-year at 250emt
    check_schedule "leap-week day" "day=364" "%D %T" "364 000emt" day 364 of every week-year
    check_schedule "day 0 of every quarter" "day=0,91,182,273" "%T" "750emt" day 0 of every quarter at 750emt
    check_schedule "every 125md" "" "%2F" "$($EMT -d 000emt +%2F)" every 1000md
    n=$($EMT timer --oncalendar every 125md | wc -l | tr -d ' '); eq "$n" 8 "every 125md is 8 firings a day"
    eq "$($EMT timer --oncalendar every 125md | sed -n 2p)" "*-*-* 03:00:00 UTC" "125emt is 03:00 UTC"
    # a time between microseconds fires at the next microsecond, never early
    eq "$($EMT timer --oncalendar every day at 333.3333333emt)" "*-*-* 07:59:59.999998 UTC" "sub-microsecond time is moved up"
    # the unit files themselves
    $EMT timer -N emt-test -o "$tmp" every day at 250emt -- /usr/bin/true "two words" 2>/dev/null
    if [ -s "$tmp/emt-test.timer" ] && [ -s "$tmp/emt-test.service" ]; then ok; else bad "unit files not written"; fi
    res=$(systemd-analyze verify --user "$tmp/emt-test.timer" 2>&1); code=$?
    # verify also loads unrelated units of this machine; only complaints about ours count
    if printf '%s\n' "$res" | grep -q 'emt-test'; then bad "systemd-analyze verify: $res"; else ok; fi
    has "$(cat "$tmp/emt-test.service")" 'ExecStart=/usr/bin/true "two words"' "service ExecStart quoting"
    has "$(cat "$tmp/emt-test.timer")" "OnCalendar=*-*-* 06:00:00 UTC" "timer OnCalendar"
else
    skipped "systemd-analyze not installed: OnCalendar lines not verified"
fi
rc 2 "timer rejects nonsense" $EMT timer --oncalendar every other tuesday
rc 2 "timer rejects a period that does not divide the day" $EMT timer --oncalendar every 300md
rc 2 "timer rejects day 371" $EMT timer --oncalendar day 371 of every week-year

echo "== cron"
out=$($EMT cron every day at 250emt -- /usr/bin/backup --tag '100%')
has "$out" "CRON_TZ=UTC" "cron sets UTC"
has "$out" '0 6 * * * /usr/bin/backup --tag 100\%' "cron daily line, % escaped"
has "$($EMT cron every day at 534emt -- true)" "48 12 * * * emt at --wait --grace 0.5md 534emt -- true" "cron sub-minute time waits"
has "$($EMT cron every week on day 6 at 000emt -- true)" "0 0 * * 0 true" "EMT weekday 6 is cron's Sunday (0)"
has "$($EMT cron day 0 of every week-year -- true)" "0 0 * * 1 emt is day=0 && true" "cron yearly guard"
eq "$($EMT cron every 100md -- true | grep -c ' true$')" 10 "cron every 100md is 10 lines"
rc 2 "cron needs a command" $EMT cron every day at 250emt

echo "== at"
out=$($EMT at --print 2030@000.5 -- echo 'a b')
has "$out" "systemd-run --user --on-calendar='2029-12-31 12:00:00 UTC' --timer-property=AccuracySec=1us -- echo 'a b'" "at prints systemd-run"
has "$out" "emt at --wait 2030@000.500 -- echo 'a b'" "at prints the wait form"
rc 1 "at refuses the past" $EMT at --wait 2020@000 -- true
rc 2 "at needs a command" $EMT at --wait +1md
if [ -z "${EMT_SKIP_SLOW:-}" ]; then
    t0=$($EMT -f unix-ns)
    out=$($EMT at --wait +0.02md -- "$EMT" -f unix-ns); t1=$out
    waited=$(( (t1 - t0) / 1000000 ))   # 0.02 md = 1728 ms
    if [ "$waited" -ge 1728 ] && [ "$waited" -lt 2600 ]; then ok; else bad "at --wait +0.02md waited $waited ms, want 1728..2600"; fi
    # a time alone that has just passed: tomorrow without --grace, now with it
    just=$($EMT -d -0.01md -f time -p 6)
    t0=$($EMT -f unix-ns); $EMT at --wait --grace 1md "$just" -- true; t1=$($EMT -f unix-ns)
    if [ $(( (t1 - t0) / 1000000 )) -lt 500 ]; then ok; else bad "--grace did not run immediately"; fi
    has "$($EMT at --print "$just" -- true)" "to run at $($EMT -d +1d -f date)" "a time alone that has passed means tomorrow"
    # watch ticks on the grid: 3 readings at precision 5 are 2 ticks of 0.864 s
    t0=$($EMT -f unix-ns); out=$($EMT watch -p 5 -c 3); t1=$($EMT -f unix-ns)
    eq "$(printf '%s\n' "$out" | sort -u | wc -l | tr -d ' ')" 3 "watch prints 3 distinct readings"
    w=$(( (t1 - t0) / 1000000 ))
    if [ "$w" -ge 864 ] && [ "$w" -lt 2200 ]; then ok; else bad "watch took $w ms for 3 readings"; fi
    if systemctl --user show-environment >/dev/null 2>&1; then
        out=$($EMT at --systemd +0.03md -- /usr/bin/touch "$tmp/fired" 2>&1); code=$?
        eq "$code" 0 "at --systemd accepted by systemd-run ($out)"
        python3 -c 'import time; time.sleep(4.5)'
        if [ -e "$tmp/fired" ]; then ok; else bad "systemd-run job did not fire within 4.5 s"; fi
    else
        skipped "no systemd user session: 'emt at --systemd' not run"
    fi
else
    skipped "slow tests (at --wait, watch, systemd-run)"
fi

echo "== vectors through the binary"
if out=$(python3 tests/vector_cli.py "$EMT" "$VECTORS" ${EMT_VECTOR_SAMPLE:-400} 2>&1); then ok; else bad "vector_cli"; fi
echo "$out"

echo
echo "emt CLI tests: $pass passed, $fail failed, $skip skipped"
[ "$fail" -eq 0 ]
