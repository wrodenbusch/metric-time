#!/bin/sh
# Runs INSIDE a throw-away alpine container:
#
#   docker run --rm -v "$PWD":/repo:ro alpine:3.20 sh /repo/os/macos/tests/portability-in-container.sh
#
# There is no Mac to build on.  The nearest available evidence that the C sources are
# plain POSIX and not glibc/gcc-specific is to build and test them with a different C
# library (musl) and a different compiler (clang, the compiler macOS uses), with the same
# strict flags.  This is NOT a macOS build: Darwin's headers and libc are not involved.
# Also here: Ruby syntax of the Homebrew formula and the plugin under zsh's sh emulation.
#
# Never sets the clock (the CLI suite skips its permission test when run as root).
set -eu
apk add --no-cache -q build-base clang bash python3 ruby zsh coreutils gawk grep sed findutils git perl tzdata >/dev/null
cp -r /repo /tmp/w && cd /tmp/w
fail=0
for cc in gcc clang; do
    echo "== libs/c with $cc ($($cc --version | head -1)) on musl"
    make -s -C libs/c clean
    if make -s -C libs/c test CC=$cc >/tmp/out 2>&1; then tail -3 /tmp/out | sed 's/^/   /'; else echo "FAIL libs/c $cc"; tail -15 /tmp/out; fail=1; fi
    echo "== os/cli with $cc on musl"
    make -s -C os/cli clean
    if make -s -C os/cli build/emt CC=$cc >/tmp/out 2>&1 && EMT=build/emt os/cli/tests/run-tests.sh >/tmp/out 2>&1; then
        tail -1 /tmp/out | sed 's/^/   /'; grep '^SKIP' /tmp/out | sed 's/^/   /' || true
    else echo "FAIL os/cli $cc"; grep -E 'FAIL|error' /tmp/out | head -15; tail -2 /tmp/out; fail=1; fi
    echo "== os/cli with $cc, settimeofday variant compiles"
    $cc -std=c99 -Wall -Wextra -Werror -pedantic -DEMT_USE_SETTIMEOFDAY -Ilibs/c/include os/cli/src/*.c libs/c/src/*.c -o /tmp/emt-std \
        && /tmp/emt-std --set 2026@346.534 --dry-run | grep -q "nothing was changed" && echo "   ok" || { echo "FAIL"; fail=1; }
done
echo "== os/macos static tests (with ruby and zsh present)"
PATH=/tmp/w/os/cli/build:$PATH os/macos/tests/run-tests.sh | sed 's/^/   /' || fail=1
os/macos/tests/run-tests.sh >/dev/null 2>&1 || fail=1
echo
[ "$fail" = 0 ] && echo "portability container: all passed" || echo "portability container: FAILED"
exit $fail
