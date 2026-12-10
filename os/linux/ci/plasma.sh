#!/usr/bin/env bash
# Lint and load the KDE Plasma 6 applet.  For CI, inside a Fedora container (Plasma 6).
set -u
PKG=$(cd "$(dirname "$0")/.." && pwd)/desktop/plasma/com.earthmetrictime.clock
fail=0
ok()  { echo "ok   $*"; }
bad() { echo "FAIL $*"; fail=$((fail + 1)); }
rpm -q plasma-workspace qt6-qtdeclarative kf6-kpackage plasma-sdk 2>/dev/null | sed 's/^/   /'
QMLLINT=$(command -v qmllint-qt6 || command -v qmllint6 || echo /usr/lib64/qt6/bin/qmllint)

echo "== qmllint"
for f in "$PKG"/contents/ui/*.qml "$PKG"/contents/config/config.qml; do
    out=$("$QMLLINT" "$f" 2>&1); code=$?
    echo "--- $(basename "$f") (exit $code)"; echo "$out" | sed 's/^/   /' | head -40
    if echo "$out" | grep -qiE "^Error|syntax error|: Error"; then bad "qmllint reports errors in $(basename "$f")"; else ok "qmllint: no errors in $(basename "$f")"; fi
done

echo "== install as a package"
export HOME=${HOME:-/root} XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-$(mktemp -d)}
chmod 700 "$XDG_RUNTIME_DIR"
if kpackagetool6 --type Plasma/Applet --install "$PKG" 2>&1 | sed 's/^/   /'; then :; fi
if kpackagetool6 --type Plasma/Applet --list 2>&1 | grep -q com.earthmetrictime.clock; then ok "kpackagetool6 installed and lists the applet"; else bad "applet not listed after install"; fi

echo "== load it in plasmoidviewer (offscreen, 20 s)"
export QT_QPA_PLATFORM=offscreen QT_LOGGING_RULES="qml.debug=true"
timeout 20 dbus-run-session -- plasmoidviewer -a com.earthmetrictime.clock >/tmp/plasmoid.log 2>&1
code=$?
echo "   plasmoidviewer exit $code (124 = still running when stopped, which is what we want)"
grep -vE "^$" /tmp/plasmoid.log | head -40 | sed 's/^/   /'
if [ "$code" = 124 ]; then ok "plasmoidviewer kept running with the applet loaded"; else bad "plasmoidviewer exited by itself ($code)"; fi
if grep -E "com.earthmetrictime.clock|main.qml|emt.js|configGeneral.qml" /tmp/plasmoid.log | grep -qiE "error|is not a type|not installed|unavailable|cannot|failed"; then
    bad "QML errors mentioning the applet's files"
else
    ok "no QML error mentions the applet's files"
fi

kpackagetool6 --type Plasma/Applet --remove com.earthmetrictime.clock 2>&1 | sed 's/^/   /'
if kpackagetool6 --type Plasma/Applet --list 2>&1 | grep -q com.earthmetrictime.clock; then bad "still listed after remove"; else ok "remove works"; fi
echo
if [ "$fail" -eq 0 ]; then echo "Plasma applet: all passed"; else echo "Plasma applet: $fail FAILED"; fi
exit "$fail"
