#!/bin/sh
# Builds the commit to publish to the read-only package repository that Packagist reads.
#
# Packagist needs composer.json at the repository root and version tags there, so the PHP package
# cannot be published from libs/php of the monorepo. This script takes the history of libs/php
# (git subtree split), adds tests/vectors.json (a copy of the monorepo's vectors/vectors.json, so the
# test suite runs in the split repository too), and creates one commit whose parents are the split
# head and, if given, the split repository's previous main. Every release is therefore a
# fast-forward of the split repository's main. Nothing is pushed: the script prints the command.
#
# Usage, from anywhere inside the monorepo checkout:
#   libs/php/tools/split-release.sh v0.1.0                          # first release
#   git fetch <split-url> main && libs/php/tools/split-release.sh v0.2.0 FETCH_HEAD
#
# TODO(owner): create the split repository (proposed: github.com/wrodenbusch/emt-php, public,
# read-only: issues and pull requests go to the monorepo), push what this script prints, then submit
# that repository's URL on packagist.org. Ideally run this from CI on each php-v* tag instead.
set -eu

tag=${1:?usage: split-release.sh <tag, e.g. v0.1.0> [<previous split main>]}
prev=${2:-}
root=$(git rev-parse --show-toplevel)
cd "$root"

case $tag in v[0-9]*.[0-9]*.[0-9]*) ;; *) echo "tag must look like v0.1.0" >&2; exit 2 ;; esac
grep -q '"name": "earthmetrictime/emt"' libs/php/composer.json || { echo "libs/php/composer.json not found" >&2; exit 2; }

split=$(git subtree split -q --prefix=libs/php HEAD)
spec=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["spec_version"])' vectors/vectors.json)

index=$(mktemp)
trap 'rm -f "$index"' EXIT
GIT_INDEX_FILE=$index git read-tree "$split"
blob=$(git hash-object -w vectors/vectors.json)
GIT_INDEX_FILE=$index git update-index --add --cacheinfo "100644,$blob,tests/vectors.json"
tree=$(GIT_INDEX_FILE=$index git write-tree)

set -- -p "$split"
if [ -n "$prev" ]; then
    set -- -p "$(git rev-parse --verify "$prev^{commit}")" "$@"
fi
commit=$(printf 'earthmetrictime/emt %s\n\nFrom libs/php at %s of the monorepo, with the conformance vectors (spec %s).\n' \
    "$tag" "$(git rev-parse --short HEAD)" "$spec" | git commit-tree "$tree" "$@")

git update-ref "refs/emt-php-split/$tag" "$commit"
echo "split commit: $commit (kept at refs/emt-php-split/$tag)"
echo "to publish (owner only):"
echo "  git push <split-repository-url> $commit:refs/heads/main $commit:refs/tags/$tag"
