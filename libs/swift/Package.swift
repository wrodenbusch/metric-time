// swift-tools-version: 6.0
// Earth Metric Time for Swift. https://earthmetrictime.com
import PackageDescription

let package = Package(
    name: "EarthMetricTime",
    platforms: [.iOS(.v17), .macOS(.v14), .watchOS(.v10), .tvOS(.v17), .visionOS(.v1)],
    products: [
        // The conforming library: the instant type, fields, formatters, parsers, arithmetic, adapters.
        .library(name: "EarthMetricTime", targets: ["EarthMetricTime"]),
        // Everything the apps and widgets need that is not user interface, so it can be tested without an Apple SDK.
        .library(name: "EMTKit", targets: ["EMTKit"]),
    ],
    targets: [
        .target(name: "EarthMetricTime"),
        .target(name: "EMTKit", dependencies: ["EarthMetricTime"]),
        .testTarget(name: "EarthMetricTimeTests", dependencies: ["EarthMetricTime"]),
        .testTarget(name: "EMTKitTests", dependencies: ["EMTKit", "EarthMetricTime"]),
    ],
    // Swift 6 language mode: complete strict-concurrency checking, with violations as errors.
    swiftLanguageModes: [.v6]
)
