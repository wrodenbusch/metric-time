#!/bin/sh
# <xbar.title>Earth Metric Time</xbar.title>
# <xbar.version>v0.1.0</xbar.version>
# <xbar.author>Earth Metric Time contributors</xbar.author>
# <xbar.desc>Shows Earth Metric Time (2026@346.534) in the menu bar: one decimal clock and calendar for the whole Earth.</xbar.desc>
# <xbar.abouturl>https://earthmetrictime.org</xbar.abouturl>
# <swiftbar.hideAbout>true</swiftbar.hideAbout>
# <swiftbar.hideRunInTerminal>true</swiftbar.hideRunInTerminal>
#
# A menu-bar plugin for xbar (https://xbarapp.com) and SwiftBar (https://swiftbar.app).
# Copy it into the plugin folder and make it executable.  The "30s" in the file name is the
# refresh interval; a milliday is 86.4 s, so 30 s keeps the last digit honest.
#
# Not yet run inside xbar or SwiftBar themselves.  Its output was checked on macOS 26 with the
# real /bin/sh, and the arithmetic against the project's vectors (os/macos/tests).  It needs nothing but /bin/sh and date:
# no emt tool, no other install.  All arithmetic is integer; fractions are truncated.
#
#   emt.30s.sh                 the plugin output
#   emt.30s.sh --stamp SECONDS the stamp of a Unix time (used by the tests)
#   emt.30s.sh --words SECONDS the display line and the date in words (used by the tests)

# stamp UNIX_SECONDS -> sets WY (week-year), D (day), MD (milliday), WD (weekday, 0 = Monday),
# WEEK, Q (quarter, 4 = leap week), LEN (364 or 371)
emt_fields() {
    s=$1
    day=$((s / 86400)); sod=$((s % 86400))
    WD=$(((day + 3) % 7))
    # Gregorian year of this week's Thursday
    z=$((day - WD + 3 + 719468))
    era=$((z / 146097)); doe=$((z - era * 146097))
    yoe=$(((doe - doe / 1460 + doe / 36524 - doe / 146096) / 365))
    doy=$((doe - (365 * yoe + yoe / 4 - yoe / 100)))
    mp=$(((5 * doy + 2) / 153))
    WY=$((yoe + era * 400)); [ "$mp" -ge 10 ] && WY=$((WY + 1))
    start=$(emt_year_start "$WY")
    next=$(emt_year_start $((WY + 1)))
    LEN=$((next - start))
    D=$((day - start))
    MD=$((sod * 1000 / 86400))
    WEEK=$((D / 7)); Q=$((D / 91))
}

# Unix day of day 0 of a week-year: the Monday of the week containing 4 January
emt_year_start() {
    y=$(($1 - 1))
    e=$((y / 400)); yo=$((y - e * 400))
    jan4=$((e * 146097 + yo * 365 + yo / 4 - yo / 100 + 309 - 719468))
    echo $((jan4 - (jan4 + 3) % 7))
}

# Sets DISPLAY ("Thursday · week 50 · Q4") and WORDS ("the 11th Thursday of Q4 2026", or
# "leap Thursday 2026"): weeks and quarters counted from 1 (SPEC section 3a).  Needs emt_fields.
emt_words() {
    set -- Monday Tuesday Wednesday Thursday Friday Saturday Sunday
    shift "$WD"; wdname=$1
    dot=$(printf '\302\267')
    y=$(printf '%04d' "$WY")
    if [ "$D" -ge 364 ]; then
        DISPLAY="$wdname $dot leap week"
        WORDS="leap $wdname $y"
    else
        wq=$(((D % 91) / 7 + 1))
        case $wq in 1) suf=st ;; 2) suf=nd ;; 3) suf=rd ;; *) suf=th ;; esac
        DISPLAY="$wdname $dot week $((WEEK + 1)) $dot Q$((Q + 1))"
        WORDS="the $wq$suf $wdname of Q$((Q + 1)) $y"
    fi
}

emt_stamp() {
    emt_fields "$1"
    printf '%04d@%03d.%03d' "$WY" "$D" "$MD"
}

if [ "${1:-}" = "--stamp" ]; then
    emt_stamp "$2"; echo
    exit 0
fi
if [ "${1:-}" = "--words" ]; then
    emt_fields "$2"; emt_words
    printf '%s\n%s\n' "$DISPLAY" "$WORDS"
    exit 0
fi

now=$(date -u +%s)
emt_fields "$now"
stamp=$(printf '%04d@%03d.%03d' "$WY" "$D" "$MD")
emt_words

# the menu-bar title
echo "$stamp | font=Menlo size=13"
echo "---"
printf '%03demt | font=Menlo\n' "$MD"
echo "$DISPLAY"
echo "$WORDS"
printf 'Day %03d of week-year %04d (%d days)\n' "$D" "$WY" "$LEN"
echo "$(date -u '+%Y-%m-%dT%H:%M:%SZ') UTC | color=gray"
echo "---"
echo "Copy stamp | bash=/bin/sh param1=-c param2=\"printf %s '$stamp' | pbcopy\" terminal=false"
echo "The week-year is not always the Gregorian year | color=gray size=11"
echo "earthmetrictime.org | href=https://earthmetrictime.org"
