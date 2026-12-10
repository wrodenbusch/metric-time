#!/bin/sh
# libs/swift, built on Linux with the official swift:6.1 image: a throwaway SwiftPM package in
# /tmp/emt-swift-batch depends on libs/swift by path and compiles swift-batch.swift as its main.
set -e
here=$(cd "$(dirname "$0")" && pwd)
lib=$(cd "$here/../../../swift" && pwd)
pkg=${TMPDIR:-/tmp}/emt-swift-batch-native
mkdir -p "$pkg/Sources/swift-batch"
cat > "$pkg/Package.swift" <<PKG
// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "swift-batch",
    dependencies: [.package(path: "$lib")],
    targets: [.executableTarget(name: "swift-batch", dependencies: [
        .product(name: "EarthMetricTime", package: "swift"), .product(name: "EMTKit", package: "swift")])]
)
PKG
cmp -s "$here/swift-batch.swift" "$pkg/Sources/swift-batch/main.swift" || cp "$here/swift-batch.swift" "$pkg/Sources/swift-batch/main.swift"
run() { docker run --rm -i --name "emt-cc-swift-$$-$1" -u "$(id -u):$(id -g)" -e HOME=/tmp \
    -v "$lib":"$lib":ro -v "$pkg":"$pkg" -w "$pkg" swift:6.1 "$@"; }
run swift build -c release -q </dev/null >&2
exec docker run --rm -i --name "emt-cc-swift-$$" ${EMT_SWIFT_DURATION_VIA_STRING:+-e EMT_SWIFT_DURATION_VIA_STRING=1} -u "$(id -u):$(id -g)" -e HOME=/tmp \
    -v "$pkg":"$pkg":ro -w "$pkg" swift:6.1 .build/release/swift-batch
