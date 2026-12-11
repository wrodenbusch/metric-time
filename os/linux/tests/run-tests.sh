#!/usr/bin/env bash
# Tests for the Linux desktop and shell pieces (everything in os/linux except the shim,
# which has its own suite in preload/tests).  No privileges; never touches the clock.
set -u
cd "$(dirname "$0")/.."
ROOT=$PWD
export PATH=$ROOT/../cli/build:$ROOT/statusbar:$PATH
VECTORS=$ROOT/../../vectors/vectors.json
pass=0 fail=0 skip=0
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
ok()   { pass=$((pass + 1)); }
bad()  { fail=$((fail + 1)); echo "FAIL: $*" >&2; }
skipped() { skip=$((skip + 1)); echo "SKIP: $*"; }
eq()   { if [ "$1" = "$2" ]; then ok; else bad "$3: got '$1' want '$2'"; fi; }
has()  { case $1 in *"$2"*) ok ;; *) bad "$3: '$2' not in: $1" ;; esac; }
run()  { local what=$1; shift; if "$@" >"$tmp/out" 2>&1; then ok; else bad "$what: $(head -3 "$tmp/out")"; fi; }
stamp_re='^[0-9]{4}@[0-9]{3}\.[0-9]{3}$'

echo "== shell helpers"
out=$(python3 tests/shell_stamp.py "$VECTORS" 2>&1); code=$?
echo "$out"
eq "$code" 0 "pure-shell emt_stamp against the vectors"
case $out in *"SKIP zsh"*) skipped "zsh not installed here: emt.zsh is tested in the container (make deb-test)" ;; esac
a=$(bash -c "source shell/emt.bash; emt_stamp 3"); b=$(emt -p 3); c=$(bash -c "source shell/emt.bash; emt_stamp 3")
if [ "$a" = "$b" ] || [ "$c" = "$b" ]; then ok; else bad "bash emt_stamp ($a) differs from emt ($b)"; fi
[[ $(bash -c "source shell/emt.bash; emt_short") =~ ^@[0-9]{3}\.[0-9]{3}$ ]] && ok || bad "emt_short"
[[ $(bash -c "source shell/emt.bash; emt_time") =~ ^[0-9]{3}emt$ ]] && ok || bad "emt_time"
out=$(bash -c 'source shell/emt.bash; PS1="\$ "; emt_prompt_install; a=$PS1; emt_prompt_install; b=$PS1; emt_prompt_uninstall; printf "%s|%s|%s" "$a" "$([ "$a" = "$b" ] && echo same)" "$PS1"')
has "$out" 'emt_short' "prompt install adds the stamp"
has "$out" '|same|$ ' "prompt install is idempotent and uninstall restores PS1"
out=$(bash --norc -ic 'source shell/emt.bash; emt_prompt_install; echo "${PS1@P}"' 2>/dev/null)
[[ $out == *@[0-9][0-9][0-9].[0-9][0-9][0-9]* ]] && ok || bad "the installed prompt expands to a short stamp: '$out'"
touch -d '2026-12-10T12:48:57.6Z' "$tmp/f"
has "$(bash -c "source shell/emt.bash; els '$tmp/f'")" " 2026@346.533 " "els shows file times as stamps"
if [ -e preload/build/libemt_preload.so ]; then
    eq "$(EMT_PRELOAD_LIB=$ROOT/preload/build/libemt_preload.so bash -c "source shell/emt.bash; emtrun python3 -c 'import time; print(time.strftime(\"%Y-%m-%d\", time.gmtime(1796906937)))'")" "2026@346" "emtrun"
else skipped "shim not built: emtrun"; fi

echo "== status bars"
line=$(emt-bar waybar 3 | head -1)
eq "$(printf '%s' "$line" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(sorted(d), d["tooltip"].count("\n"))')" "['alt', 'class', 'text', 'tooltip'] 2" "waybar line is one valid JSON object"
[[ $(printf '%s' "$line" | python3 -c 'import json,sys; print(json.load(sys.stdin)["text"])') =~ $stamp_re ]] && ok || bad "waybar text"
eq "$(printf '%s' "$line" | python3 -c 'import json,sys; print(json.load(sys.stdin)["tooltip"].split("\n")[0])')" "$(emt -f words-display)" \
   "waybar tooltip shows the 1-based labels (Thursday · week 50 · Q4)"
[[ $(emt-bar polybar 3 | head -1) =~ $stamp_re ]] && ok || bad "polybar line"
[[ $(emt-bar i3blocks 3 | head -1) =~ $stamp_re ]] && ok || bad "i3blocks line"
[[ $(emt-bar tmux) =~ $stamp_re ]] && ok || bad "tmux reading"
[[ $(emt-bar short | head -1) =~ ^@[0-9]{3}\.[0-9]{3}$ ]] && ok || bad "short"
# the long-running modes tick on the grid: two lines at precision 5 are 0.864 s apart
t0=$(emt -f unix-ns); n=$(emt-bar plain 5 | head -3 | sort -u | wc -l); t1=$(emt -f unix-ns)
eq "$n" 3 "emt-bar prints a new line per tick"
w=$(( (t1 - t0) / 1000000 )); if [ "$w" -ge 864 ] && [ "$w" -lt 2300 ]; then ok; else bad "3 ticks took $w ms"; fi
# a clock whose reader has gone must not linger until its next tick (86.4 s at precision 3)
t0=$(emt -f unix-ns); emt-bar plain 3 | head -1 >/dev/null; t1=$(emt -f unix-ns)
if [ $(( (t1 - t0) / 1000000 )) -lt 1000 ]; then ok; else bad "emt-bar lingered $(( (t1 - t0) / 1000000 )) ms after its reader left"; fi
# i3status wrapper on recorded output, both formats
out=$(printf '{"version":1}\n[\n[{"name":"load","full_text":"0.1"}]\n,[{"name":"load","full_text":"0.2"}]\n' | emt-bar i3status)
eq "$(printf '%s\n' "$out" | python3 -c '
import json, sys
l = sys.stdin.read().split("\n")
json.loads(l[0]); assert l[1] == "["
a = json.loads(l[2]); b = json.loads(l[3][1:]); assert l[3][0] == ","
print(a[0]["name"], a[1]["full_text"], b[0]["name"], b[1]["full_text"], "@" in a[0]["full_text"])')" "emt 0.1 emt 0.2 True" "i3status wrapper keeps the i3bar protocol valid"
[[ $(echo "load: 0.1" | emt-bar i3status) =~ ^[0-9]{4}@[0-9]{3}\.[0-9]{3}\ \|\ load:\ 0\.1$ ]] && ok || bad "i3status plain text"
emt-bar nope >/dev/null 2>&1; eq $? 2 "emt-bar rejects an unknown mode"
python3 - <<'PY' && ok || bad "waybar.jsonc is not valid JSON once comments are stripped"
import json, re
text = open("statusbar/waybar.jsonc").read()
body = "\n".join(l for l in text.split("\n") if not l.lstrip().startswith("//"))
d = json.loads(body)
assert d["custom/emt"]["exec"].startswith("emt-bar waybar") and d["custom/emt"]["return-type"] == "json"
PY
if command -v tmux >/dev/null; then
    # tmux only runs #(...) for an attached client: give it a real one on a pseudo-terminal
    out=$(python3 tests/tmux_status.py statusbar/tmux.conf 2>/dev/null)
    [[ $out =~ $stamp_re ]] && ok || bad "tmux did not draw a stamp in its status line: '$out'"
    eq "$out" "$(emt -p 3)" "the stamp tmux drew is the present one" 
else skipped "tmux not installed"; fi

echo "== desktop widgets (static checks only: neither desktop is installed here)"
G=desktop/gnome-shell/emt-clock@earthmetrictime.org
K=desktop/plasma/org.earthmetrictime.clock
if command -v node >/dev/null; then
    out=$(node desktop/js/test_core.mjs "$VECTORS" 2>&1); code=$?
    echo "$out"
    eq "$code" 0 "desktop JS core against the vectors (and both packaged copies in sync)"
    for f in $G/extension.js $G/prefs.js $G/emt.js; do
        cp "$f" "$tmp/check.mjs"; run "ES module syntax of $f" node --check "$tmp/check.mjs"
    done
    # the GNOME copy really exports what extension.js imports
    cp $G/emt.js "$tmp/emt.mjs"
    eq "$(cd "$tmp" && node --input-type=module -e "
import * as m from './emt.mjs';
import {readFileSync} from 'node:fs';
const src = readFileSync('$ROOT/$G/extension.js', 'utf8');
const names = src.match(/import \{([^}]*)\} from '.\/emt.js'/)[1].split(',').map(s => s.trim());
console.log(names.every(n => typeof m[n] === 'function'), m.emtFormatStamp(1796906937600, 3));")" "true 2026@346.534" "extension.js imports exist in emt.js"
    # QML loads the plain script: every Emt.name used in the QML is defined in it
    eq "$(node -e "
const vm = require('vm'), fs = require('fs');
const ctx = {}; vm.createContext(ctx); vm.runInContext(fs.readFileSync('$K/contents/code/emt.js', 'utf8'), ctx);
const qml = fs.readFileSync('$K/contents/ui/main.qml', 'utf8');
const used = [...new Set([...qml.matchAll(/Emt\.(\w+)/g)].map(m => m[1]))];
console.log(used.length > 3 && used.every(n => typeof ctx[n] === 'function'));")" "true" "main.qml only calls functions that exist in emt.js"
else skipped "node not installed: desktop JS not checked"; fi
run "GNOME metadata.json" python3 -c "
import json; m = json.load(open('$G/metadata.json'))
assert m['uuid'] == 'emt-clock@earthmetrictime.org' == '$(basename $G)'
assert m['settings-schema'] == 'org.gnome.shell.extensions.emt-clock' and all(v.isdigit() for v in m['shell-version'])"
run "Plasma metadata.json" python3 -c "
import json; m = json.load(open('$K/metadata.json'))
assert m['KPlugin']['Id'] == 'org.earthmetrictime.clock' == '$(basename $K)' and m['KPackageStructure'] == 'Plasma/Applet'"
run "Plasma config XML is well-formed and matches the QML" python3 -c "
import xml.dom.minidom as x, re
d = x.parse('$K/contents/config/main.xml'); names = {e.getAttribute('name') for e in d.getElementsByTagName('entry')}
qml = open('$K/contents/ui/main.qml').read(); cfg = open('$K/contents/ui/configGeneral.qml').read()
assert names == set(re.findall(r'Plasmoid\.configuration\.(\w+)', qml)) == set(re.findall(r'cfg_(\w+)', cfg)), names"
if command -v glib-compile-schemas >/dev/null; then
    mkdir -p "$tmp/schemas"
    run "GSettings schema compiles (--strict)" glib-compile-schemas --strict --targetdir="$tmp/schemas" $G/schemas
    # the keys the JavaScript reads exist in the schema
    run "schema keys match the code" python3 -c "
import re, xml.dom.minidom as x
keys = {k.getAttribute('name') for k in x.parse('$G/schemas/org.gnome.shell.extensions.emt-clock.gschema.xml').getElementsByTagName('key')}
used = set()
for f in ('$G/extension.js', '$G/prefs.js'):
    used |= set(re.findall(r\"(?:get_string|get_int|set_string|bind)\('([a-z-]+)'\", open(f).read()))
assert used == keys, (used, keys)"
else skipped "glib-compile-schemas not installed"; fi

echo "== systemd examples"
for name in emt-noon-chime emt-new-year; do
    case $name in
        emt-noon-chime) emt timer -N $name -o "$tmp" every day at 500emt -- /usr/bin/logger -t emt "500emt: half of the day has passed" 2>/dev/null ;;
        emt-new-year)   emt timer -N $name -o "$tmp" day 0 of every week-year -- /usr/bin/logger -t emt "day 0: a new week-year begins" 2>/dev/null ;;
    esac
    for ext in timer service; do
        if diff -q "$tmp/$name.$ext" "systemd/$name.$ext" >/dev/null; then ok; else bad "systemd/$name.$ext is not what emt timer generates"; fi
    done
done
if command -v systemd-analyze >/dev/null; then
    res=$(systemd-analyze verify --user systemd/emt-noon-chime.timer systemd/emt-new-year.timer 2>&1)
    if printf '%s\n' "$res" | grep -q 'emt-'; then bad "systemd-analyze verify: $res"; else ok; fi
else skipped "systemd-analyze not installed"; fi

echo "== install / uninstall"
if make -s install DESTDIR="$tmp/root" PREFIX=/usr >"$tmp/install.log" 2>&1; then ok; else bad "make install: $(tail -3 "$tmp/install.log")"; fi
for f in usr/bin/emt usr/bin/emt-bar usr/lib/libemt_preload.so usr/share/man/man1/emt.1 \
         usr/share/bash-completion/completions/emt usr/share/zsh/site-functions/_emt \
         usr/share/fish/vendor_completions.d/emt.fish usr/share/emt/shell/emt.bash usr/share/emt/shell/emt.zsh \
         usr/share/emt/shell/emt.fish usr/share/emt/statusbar/waybar.jsonc usr/share/emt/systemd/emt-new-year.timer \
         usr/share/gnome-shell/extensions/emt-clock@earthmetrictime.org/extension.js \
         usr/share/gnome-shell/extensions/emt-clock@earthmetrictime.org/emt.js \
         usr/share/plasma/plasmoids/org.earthmetrictime.clock/contents/ui/main.qml \
         usr/share/plasma/plasmoids/org.earthmetrictime.clock/contents/code/emt.js; do
    if [ -e "$tmp/root/$f" ]; then ok; else bad "not installed: $f"; fi
done
eq "$("$tmp/root/usr/bin/emt" -d 2026-12-10 -f date)" "2026@346" "the installed binary runs"
make -s uninstall DESTDIR="$tmp/root" PREFIX=/usr >/dev/null 2>&1
left=$(find "$tmp/root" -type f | head -5)
eq "$left" "" "uninstall removes every file"

echo
echo "linux tests: $pass passed, $fail failed, $skip skipped"
[ "$fail" -eq 0 ]
