// swift-tools-version: 6.0
// Platform-independent core of the Spectavi iPhone app: geodesy, camera-space
// math, calibration, label layout and the API client. It has no UIKit or ARKit
// dependency, so `swift test` runs on Linux in CI as well as on a Mac.
import PackageDescription

let package = Package(
    name: "SpectaviKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "SpectaviKit", targets: ["SpectaviKit"]),
    ],
    targets: [
        .target(name: "SpectaviKit"),
        .testTarget(name: "SpectaviKitTests", dependencies: ["SpectaviKit"]),
    ]
)
