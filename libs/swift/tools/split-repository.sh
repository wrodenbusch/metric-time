#!/usr/bin/env bash
# Prepare the stand-alone repository the Swift package is published from (review blocker B1).
#
# SwiftPM can only depend on a package by URL, and the Swift Package Index can only list it,
# when Package.swift is at the root of a repository and the release tags are bare semver
# ("0.1.0"). In this 22-language monorepo neither is possible, so the package is published
# from its own repository, made from libs/swift's history with `git subtree split`.
#
# This script does everything up to the owner's steps. It never pushes, never creates a remote
# repository and never tags: it writes a ready-to-push repository into a directory of your
# choice and prints what is left to do.
#
#     libs/swift/tools/split-repository.sh /tmp/metric-time-swift
#
set -euo pipefail

out=${1:?usage: split-repository.sh <empty output directory>}
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
[ ! -e "$out" ] || [ -z "$(ls -A "$out")" ] || { echo "error: $out is not empty" >&2; exit 1; }

# 1. libs/swift's history as a tree of its own (prints a commit; creates no branch).
sha=$(git -C "$root" subtree split -q --prefix libs/swift HEAD)
mkdir -p "$out"
git -C "$out" init -q -b main
git -C "$out" fetch -q "$root" "$sha"
git -C "$out" checkout -q -B main FETCH_HEAD

# 2. The shared test vectors, at the same relative place the tests look for them
#    (the tests walk up from their own file to the first vectors/vectors.json).
mkdir -p "$out/vectors"
cp "$root/vectors/vectors.json" "$out/vectors/vectors.json"
spec=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["spec_version"])' "$root/vectors/vectors.json")
git -C "$out" add vectors/vectors.json
git -C "$out" -c user.name="Earth Metric Time contributors" -c user.email="noreply@earthmetrictime.org" \
    commit -q -m "Test vectors from the specification repository (spec $spec)"

echo "Ready: $out (branch main, $(git -C "$out" rev-list --count HEAD) commits, vectors spec $spec)"
cat <<'STEPS'

Owner's steps (TODO(owner)):
  1. Create the empty public repository, e.g. github.com/wrodenbusch/metric-time-swift
     (the name is the owner's choice; README.md assumes this one).
  2. cd <output> && git remote add origin git@github.com:wrodenbusch/metric-time-swift.git
     && git push -u origin main
  3. Check that the copied CI (.github/workflows/ci.yml) is green on macOS and Linux.
  4. git tag 0.1.0 && git push origin 0.1.0
  5. Submit the repository URL at https://swiftpackageindex.com/add-a-package.
Re-run this script (into a fresh directory, then fetch/merge) for each later release so that
the vectors stay in step with the specification.
STEPS
