// swift-tools-version: 6.0
// EMTKit: what the Earth Metric Time apps and widgets need that is not user interface, so it
// can be tested without an Apple SDK. App plumbing for this repository's apps only — it is
// NOT a published library and has no API stability guarantee. (It includes the code that
// asks macOS to set the system clock with administrator rights, which does not belong in a
// general-purpose package.) The published library is `libs/swift` (EarthMetricTime).
import PackageDescription

let package = Package(
    name: "EMTKit",
    platforms: [.iOS(.v17), .macOS(.v14), .watchOS(.v10), .tvOS(.v17), .visionOS(.v1)],
    products: [
        .library(name: "EMTKit", targets: ["EMTKit"]),
    ],
    dependencies: [
        .package(path: "../../../libs/swift"),
    ],
    targets: [
        .target(name: "EMTKit", dependencies: [.product(name: "EarthMetricTime", package: "swift")]),
        .testTarget(
            name: "EMTKitTests",
            dependencies: ["EMTKit", .product(name: "EarthMetricTime", package: "swift")]),
    ],
    swiftLanguageModes: [.v6]
)
