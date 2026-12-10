#!/usr/bin/env bash
# Install the Homebrew formula draft for real, from a local tap, building from a tarball of
# this checkout (the formula's own url/sha256 are placeholders: there is no release yet).
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
fail=0
ok()  { echo "ok   $*"; }
bad() { echo "FAIL $*"; fail=$((fail + 1)); }
brew --version | head -1
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 HOMEBREW_NO_ANALYTICS=1

tar=/tmp/emt-0.1.0.tar.gz
git -C "$ROOT" archive --format=tar.gz --prefix=emt-0.1.0/ -o "$tar" HEAD
sha=$(shasum -a 256 "$tar" | cut -d' ' -f1)
brew tap-new --no-git emt-ci/local >/dev/null && ok "local tap created"
tap=$(brew --repository emt-ci/local)
sed -e "s|^  url \".*|  url \"file://$tar\"|" -e "s|^  sha256 \".*|  sha256 \"$sha\"|" -e '/^  head /d' \
    "$ROOT/os/macos/homebrew/emt.rb" > "$tap/Formula/emt.rb"
ruby -c "$tap/Formula/emt.rb" >/dev/null && ok "formula: Ruby syntax"

if brew install --build-from-source emt-ci/local/emt 2>&1 | tail -25; then :; fi
if brew list emt-ci/local/emt >/dev/null 2>&1; then ok "brew install --build-from-source succeeded"; else bad "brew install failed"; fi
brew list emt-ci/local/emt 2>/dev/null | sed 's/^/   /'
pfx=$(brew --prefix)
[ "$("$pfx/bin/emt" -d 2026-12-10T12:48:57.6Z)" = "2026@346.534" ] && ok "the brewed emt works" || bad "the brewed emt"
man -w emt >/dev/null 2>&1 && ok "man page found" || echo "   note: man -w emt does not find the page"
if brew test emt-ci/local/emt 2>&1 | tail -15; then :; fi
brew test emt-ci/local/emt >/dev/null 2>&1 && ok "brew test passed (CLI checks and a C program linked against libemt)" || bad "brew test failed"
echo "--- brew audit --strict (complaints expected: placeholder url and sha256, no release yet)"
brew audit --strict emt-ci/local/emt 2>&1 | tail -20 | sed 's/^/   /'
echo "--- brew style"
brew style emt-ci/local/emt 2>&1 | tail -15 | sed 's/^/   /'
brew uninstall emt-ci/local/emt >/dev/null 2>&1 && ok "brew uninstall" || bad "brew uninstall"
[ ! -e "$pfx/bin/emt" ] && ok "nothing left in $pfx/bin" || bad "emt still installed"
brew untap emt-ci/local >/dev/null 2>&1
echo
if [ "$fail" -eq 0 ]; then echo "Homebrew formula: all passed"; else echo "Homebrew formula: $fail FAILED"; fi
exit "$fail"
