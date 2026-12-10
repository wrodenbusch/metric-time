# STATUS: os/macos

**UNTESTED. No part of this has been compiled or run on macOS.** There was no Mac. What follows
separates what was checked on Linux from what has never executed anywhere.

Licence: none chosen by the project owner. The Homebrew formula has no `license` line and says
why; Homebrew core would not accept it as is.

## Checked on Linux (2026-12-10)

`tests/run-tests.sh` (host) and `tests/portability-in-container.sh` (alpine:3.20):

| What | Result |
|---|---|
| `libs/c` and `os/cli` built with **clang 17.0.6** and with gcc 13.2, both on **musl**, `-std=c99 -Wall -Wextra -Werror -pedantic` | no warnings; `libs/c` vectors 669 577 checks, 0 failures per compiler; `os/cli` suite 130 passed, 3 skipped per compiler |
| `-DEMT_USE_SETTIMEOFDAY` variant | compiles with both; `--dry-run` works; the `settimeofday` call itself never executed |
| xbar/SwiftBar plugin arithmetic | 5 359 vector instants (1970 on) under dash, bash, `bash --posix`, busybox sh and zsh in sh emulation: 0 failures each |
| plugin output | title line, two separators, `--stamp` |
| launchd plist | parses with Python `plistlib`; arguments as intended |
| Homebrew formula | `ruby -c` syntax only (Ruby 3.3 in the container) |

This is evidence that the C is portable POSIX and not tied to glibc or gcc. It is **not** a
macOS build: Darwin's headers, libc, `getopt_long`, `poll` on pipes, and time-zone database were
not involved. clang did find one diagnostic gcc had not (since fixed), so expect that a real
macOS build may find another.

## Never executed

- Compiling anything with Apple clang against the macOS SDK; the `uname -s` = `Darwin` branch
  of `libs/c/Makefile` (`.dylib`, `-install_name`).
- `emt --set` on macOS, with either system call; the interaction with `timed`.
- The plugin inside xbar or SwiftBar; macOS's `/bin/sh` (bash 3.2 in POSIX mode) and BSD `date`.
- launchd loading the agent; behaviour across sleep and wake.
- `brew install`, `brew audit`, `brew test`. The formula's `url`, `sha256` and `head` are
  placeholders: there is no release tarball and no public repository.
- `ls -l -D ... | emt filter` with BSD `ls`.

## To build and test on a Mac

    xcode-select --install
    git clone <this repository> emt && cd emt
    make -C libs/c check                    # needs python3; ASan/UBSan are in Apple clang
    make -C os/cli test                     # skips systemd parts; needs bash, python3
    sh os/macos/tests/run-tests.sh          # plugin under /bin/sh, plist, formula syntax
    os/cli/build/emt; os/cli/build/emt cal; os/cli/build/emt explain
    os/cli/build/emt --set now --dry-run
    os/cli/build/emt --set now              # as a normal user: must fail with EPERM, exit 1
    plutil -lint os/macos/launchd/com.earthmetrictime.example-daily.plist
    sh os/macos/xbar/emt.30s.sh
    brew install --build-from-source --HEAD ./os/macos/homebrew/emt.rb   # after fixing `head`

Likely first failures, if any: a clang `-Werror` diagnostic (use `STRICT="-std=c99 -Wall -Wextra"`);
`os/cli/tests/run-tests.sh` using GNU-only options of `touch -d`, `ls --time-style`,
`date +%s` variants and `/proc/self/status` (the suite is written for Linux; the tool is not);
the test of `--local` if the zone names differ.
