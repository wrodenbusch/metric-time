#!/bin/sh
# Runs INSIDE a throw-away ubuntu:24.04 container (see `make deb-test`).  Installs the
# .deb, checks the installed tree works, exercises the zsh and fish pieces that the build
# machine has no interpreter for, then removes the package and checks nothing is left.
#
# It never sets the clock: the only clock-setting call is --dry-run.  (The container's
# root has no CAP_SYS_TIME either, and the container is not privileged.)
set -eu
fail=0
ok()  { echo "ok   $*"; }
bad() { echo "FAIL $*"; fail=$((fail + 1)); }
check() { what=$1; shift; if "$@" >/tmp/out 2>&1; then ok "$what"; else bad "$what: $(head -3 /tmp/out)"; fi; }

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq >/dev/null
apt-get install -y -qq --no-install-recommends zsh fish man-db python3-minimal bash-completion >/dev/null 2>&1
echo "zsh $(zsh --version | cut -d' ' -f2), fish $(fish --version | cut -d' ' -f3)"

check "dpkg -i" dpkg -i "$DEB"
check "emt runs" emt
check "emt --version" emt --version
[ "$(emt -d 2026-12-10T12:48:57.6Z)" = "2026@346.534" ] && ok "installed emt converts" || bad "installed emt converts"
check "emt --set --dry-run" emt --set 2026@346.534 --dry-run
grep -q "nothing was changed" /tmp/out && ok "dry run changed nothing" || bad "dry run output"
check "man page is found" man -w emt
check "man page renders without warnings" sh -c 'test -z "$(MANWIDTH=80 man --warnings emt 2>&1 >/dev/null)"'
check "emt-bar" sh -c 'emt-bar tmux | grep -q @'
check "shim installed" test -f /usr/lib/libemt_preload.so
[ "$(EMT_PRELOAD=1 LD_PRELOAD=/usr/lib/libemt_preload.so python3 -c 'import time; print(time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(1796906937)))')" = "2026@346.53399" ] \
    && ok "installed shim rewrites python strftime" || bad "installed shim"
check "GNOME extension files" test -f /usr/share/gnome-shell/extensions/emt-clock@earthmetrictime.org/schemas/gschemas.compiled
check "Plasma applet files" test -f /usr/share/plasma/plasmoids/org.earthmetrictime.clock/contents/ui/main.qml

echo "-- bash"
check "bash completion loads and completes" bash -c '
    . /usr/share/bash-completion/bash_completion
    . /usr/share/bash-completion/completions/emt
    COMP_WORDS=(emt ex); COMP_CWORD=1; _emt; [ "${COMPREPLY[*]}" = explain ]'
check "bash prompt helper" bash -c '. /usr/share/emt/shell/emt.bash; [ "$(emt_stamp 3)" = "$(emt -p 3)" ] || [ "$(emt_stamp 3)" = "$(emt -p 3)" ]'

echo "-- zsh"
check "zsh completion file parses" zsh -n /usr/share/zsh/vendor-completions/_emt
check "zsh registers _emt for emt" zsh -fc 'fpath=(/usr/share/zsh/vendor-completions $fpath); autoload -U compinit; compinit -u -d /tmp/zcd; [[ $_comps[emt] == _emt ]]'
check "zsh helper parses" zsh -n /usr/share/emt/shell/emt.zsh
check "zsh emt_stamp matches emt" zsh -fc 'source /usr/share/emt/shell/emt.zsh; a=$(emt_stamp 3); b=$(emt -p 3); c=$(emt_stamp 3); [[ $a == $b || $c == $b ]]'
check "zsh prompt install/uninstall" zsh -fc 'source /usr/share/emt/shell/emt.zsh; emt_prompt_install; __emt_precmd; [[ $psvar[9] == *@* && $RPROMPT == *9v* ]]; emt_prompt_uninstall; [[ -z $RPROMPT ]]'
cd /repo/os/linux
if python3 tests/shell_stamp.py /repo/vectors/vectors.json >/tmp/out 2>&1 && grep -q "zsh emt_stamp: .* 0 failures" /tmp/out; then
    ok "zsh emt_stamp against the vectors: $(grep zsh /tmp/out)"
else
    bad "zsh emt_stamp vectors: $(cat /tmp/out | tail -3)"
fi

echo "-- fish"
check "fish completion file parses" fish -n /usr/share/fish/vendor_completions.d/emt.fish
check "fish helper parses" fish -n /usr/share/emt/shell/emt.fish
check "fish completes subcommands" fish -c 'complete -C "emt ex" | string match -q "explain*"'
check "fish completes forms" fish -c 'complete -C "emt --form res" | string match -q "restricted*"'
check "fish helpers run" fish -c 'source /usr/share/emt/shell/emt.fish; emt_short | string match -q "@*"; and emt_prompt | string match -q "*@*"'
check "fish els" fish -c 'source /usr/share/emt/shell/emt.fish; els /etc/hostname | string match -q "*@*"'

echo "-- remove"
check "dpkg -r" dpkg -r emt
left=$(find /usr -path '*emt*' \( -name 'emt*' -o -name '_emt' -o -name 'libemt*' -o -path '*earthmetrictime*' \) 2>/dev/null | grep -v '/zsh/functions/' | head -5)
[ -z "$left" ] && ok "nothing left behind after removal" || bad "left behind: $left"

echo
[ "$fail" -eq 0 ] && echo "container test: all passed" || echo "container test: $fail FAILED"
exit "$fail"
