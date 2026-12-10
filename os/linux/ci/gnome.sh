#!/usr/bin/env bash
# Load the GNOME Shell extension in a real, headless GNOME Shell and look at what it did.
# For CI (ubuntu-24.04: GNOME Shell 46).  Run inside `dbus-run-session -- os/linux/ci/gnome.sh`.
set -u
UUID=emt-clock@earthmetrictime.com
SRC=$(cd "$(dirname "$0")/.." && pwd)/desktop/gnome-shell/$UUID
DST=$HOME/.local/share/gnome-shell/extensions/$UUID
fail=0
ok()  { echo "ok   $*"; }
bad() { echo "FAIL $*"; fail=$((fail + 1)); }

gnome-shell --version
mkdir -p "$(dirname "$DST")"
cp -r "$SRC" "$DST"
glib-compile-schemas "$DST/schemas" && ok "schema compiled" || bad "glib-compile-schemas"
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-$(mktemp -d)}
chmod 700 "$XDG_RUNTIME_DIR"
gsettings set org.gnome.shell disable-user-extensions false
gsettings set org.gnome.shell enabled-extensions "['$UUID']"

gnome-shell --headless --wayland --virtual-monitor 1280x720 --unsafe-mode >/tmp/gnome-shell.log 2>&1 &
shell_pid=$!
# wait (one blocking loop on the bus name, at most 60 s) for the shell to own org.gnome.Shell
python3 - <<'PY'
import subprocess, time, sys
for _ in range(60):
    r = subprocess.run(["gdbus", "call", "--session", "--dest", "org.gnome.Shell", "--object-path", "/org/gnome/Shell",
                        "--method", "org.freedesktop.DBus.Properties.Get", "org.gnome.Shell", "ShellVersion"],
                       capture_output=True, text=True)
    if r.returncode == 0:
        print("   shell is up:", r.stdout.strip()); sys.exit(0)
    time.sleep(1)
sys.exit(1)
PY
[ $? = 0 ] && ok "gnome-shell --headless started" || { bad "gnome-shell did not come up"; tail -30 /tmp/gnome-shell.log; exit 1; }
python3 -c 'import time; time.sleep(5)'

ev() { gdbus call --session --dest org.gnome.Shell --object-path /org/gnome/Shell --method org.gnome.Shell.Eval "$1"; }
info=$(gnome-extensions info "$UUID" 2>&1); echo "$info" | sed 's/^/   /'
case $info in *"State: ACTIVE"*|*"State: ENABLED"*) ok "extension state is active" ;; *) bad "extension is not active" ;; esac

stamp_re='[0-9]{4}@[0-9]{3}\.[0-9]{3}'
labels=$(ev "Main.panel.statusArea.dateMenu._clockDisplay.get_parent().get_children().map(c => (c.visible ? '' : '(hidden)') + (c.text ?? c.constructor.name)).join(' | ')")
echo "   children of the clock box: $labels"
if echo "$labels" | grep -Eq "$stamp_re"; then ok "augment mode: a stamp label sits in the panel's clock box"; else bad "no stamp label in the clock box"; fi
shown=$(echo "$labels" | grep -Eo "$stamp_re" | head -1)
now=$(emt -p 3 2>/dev/null || true)
[ -n "$now" ] && { [ "$shown" = "$now" ] && ok "the label shows the present stamp ($shown)" || echo "   note: label $shown, emt $now (a tick may have passed)"; }

SG="gsettings --schemadir $DST/schemas"
$SG set org.gnome.shell.extensions.emt-clock mode replace
python3 -c 'import time; time.sleep(2)'
labels=$(ev "Main.panel.statusArea.dateMenu._clockDisplay.get_parent().get_children().map(c => (c.visible ? '' : '(hidden)') + (c.text ?? c.constructor.name)).join(' | ')")
echo "   replace mode: $labels"
vis=$(ev "Main.panel.statusArea.dateMenu._clockDisplay.visible")
case $vis in *false*) ok "replace mode hides the stock clock text" ;; *) bad "replace mode did not hide the clock: $vis" ;; esac

$SG set org.gnome.shell.extensions.emt-clock form time
$SG set org.gnome.shell.extensions.emt-clock precision 5
python3 -c 'import time; time.sleep(2)'
labels=$(ev "Main.panel.statusArea.dateMenu._clockDisplay.get_parent().get_children().map(c => c.text ?? '').join(' | ')")
echo "   form=time precision=5: $labels"
if echo "$labels" | grep -Eq '[0-9]{3}\.[0-9]{2}emt'; then ok "settings change the reading live (534.12emt form)"; else bad "form/precision change not reflected"; fi
a=$(echo "$labels" | grep -Eo '[0-9]{3}\.[0-9]{2}emt' | head -1)
python3 -c 'import time; time.sleep(2.2)'
b=$(ev "Main.panel.statusArea.dateMenu._clockDisplay.get_parent().get_children().map(c => c.text ?? '').join(' | ')" | grep -Eo '[0-9]{3}\.[0-9]{2}emt' | head -1)
[ -n "$b" ] && [ "$a" != "$b" ] && ok "the label ticks ($a -> $b)" || bad "the label did not tick ($a -> $b)"

gnome-extensions disable "$UUID"
python3 -c 'import time; time.sleep(2)'
vis=$(ev "Main.panel.statusArea.dateMenu._clockDisplay.visible")
labels=$(ev "Main.panel.statusArea.dateMenu._clockDisplay.get_parent().get_children().map(c => c.text ?? '').join(' | ')")
case $vis in *true*) ok "disable restores the stock clock" ;; *) bad "clock still hidden after disable" ;; esac
if echo "$labels" | grep -q 'emt'; then bad "our label is still there after disable: $labels"; else ok "disable removes the label"; fi

gnome-extensions enable "$UUID"
python3 -c 'import time; time.sleep(2)'
case $(gnome-extensions info "$UUID") in *"State: ACTIVE"*|*"State: ENABLED"*) ok "re-enable works" ;; *) bad "re-enable failed" ;; esac

kill "$shell_pid" 2>/dev/null
wait "$shell_pid" 2>/dev/null
echo "--- gnome-shell log lines that mention the extension or a JS error"
grep -iE "emt-clock|JS ERROR|SyntaxError|TypeError|ReferenceError" /tmp/gnome-shell.log | head -20
if grep -E "JS ERROR" /tmp/gnome-shell.log | grep -q "emt"; then bad "JS errors from the extension in the shell log"; else ok "no JS error from the extension in the shell log"; fi
echo
if [ "$fail" -eq 0 ]; then echo "GNOME Shell extension: all passed"; else echo "GNOME Shell extension: $fail FAILED"; fi
exit "$fail"
