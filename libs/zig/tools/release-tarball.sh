#!/bin/sh
# SPDX-License-Identifier: MIT OR Apache-2.0
#
# Builds the release asset for the Zig package from a commit of this repository:
#
#     libs/zig/tools/release-tarball.sh [COMMIT]      (default HEAD; run from anywhere in the repo)
#
# Zig packages are fetched from a git URL or a tarball, and the package root must hold
# build.zig.zon. `zig fetch` cannot name a subdirectory, and the repository root is not
# the package, so the package is published as a tarball of libs/zig alone, attached to
# a GitHub release:
#
#     emt-zig-<version>.tar.gz   containing   emt-zig-<version>/{build.zig, build.zig.zon, ...}
#
# Zig strips the single top-level directory. Only the files listed in `.paths` of
# build.zig.zon are archived, so the tarball holds exactly what Zig hashes.
#
# The owner's steps after running this (TODO(owner)):
#   1. git tag zig-v<version> COMMIT && git push origin zig-v<version>
#   2. create a GitHub release for that tag and attach the tarball printed below
#   3. from a scratch project:
#        zig fetch --save https://github.com/wrodenbusch/metric-time/releases/download/zig-v<version>/emt-zig-<version>.tar.gz
#      and check that the hash it writes equals the one printed below.
set -eu
commit=${1:-HEAD}
top=$(git rev-parse --show-toplevel)
cd "$top"
zon=$(git show "$commit:libs/zig/build.zig.zon")
version=$(printf '%s\n' "$zon" | sed -n 's/^ *\.version = "\(.*\)",$/\1/p')
[ -n "$version" ] || { echo "no .version in build.zig.zon" >&2; exit 1; }
# The .paths entries: quoted strings between `.paths = .{` and the closing `},`.
paths=$(printf '%s\n' "$zon" | sed -n '/\.paths = \.{/,/},/p' | sed -n 's/^ *"\(.*\)",$/\1/p')
[ -n "$paths" ] || { echo "no .paths in build.zig.zon" >&2; exit 1; }
out="$top/libs/zig/zig-out/emt-zig-$version.tar.gz"
mkdir -p "$(dirname "$out")"
# shellcheck disable=SC2086  # the paths are a word list on purpose; none contain spaces
git archive --format=tar --prefix="emt-zig-$version/" "$commit:libs/zig" $paths | gzip -n -9 > "$out"
echo "$out"
sha256sum "$out"
if command -v zig >/dev/null 2>&1; then
    printf 'zig package hash: '
    zig fetch "$out"
fi
