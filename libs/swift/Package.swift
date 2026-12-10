// swift-tools-version: 6.0
// Earth Metric Time for Swift. https://earthmetrictime.com
// SPDX-License-Identifier: MIT OR Apache-2.0
import PackageDescription

let package = Package(
    name: "EarthMetricTime",
    // The lowest systems with Swift's `Duration` and `Clock` (iOS 16 / macOS 13); `FormatStyle`
    // needs only iOS 15 / macOS 12, and the `Int128` accessors are gated with `@available`.
    platforms: [.iOS(.v16), .macOS(.v13), .watchOS(.v9), .tvOS(.v16), .visionOS(.v1)],
    products: [
        // The conforming library: the instant type, fields, formatters, parsers, arithmetic, adapters.
        // (The apps' plumbing, EMTKit, lives in apps/apple/EMTKit and is not part of this package.)
        .library(name: "EarthMetricTime", targets: ["EarthMetricTime"]),
    ],
    targets: [
        .target(name: "EarthMetricTime"),
        .testTarget(name: "EarthMetricTimeTests", dependencies: ["EarthMetricTime"]),
    ],
    // Swift 6 language mode: complete strict-concurrency checking, with violations as errors.
    swiftLanguageModes: [.v6]
)
