// swift-tools-version:5.9
// Builds Recall's ranking engine (Recall/Core) as a standalone package so it
// can be unit-tested with `swift test` on any Mac, no simulator required.
import PackageDescription

let package = Package(
    name: "RecallCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "RecallCore", targets: ["RecallCore"])],
    targets: [
        .target(name: "RecallCore", path: "Recall/Core"),
        .testTarget(name: "RecallCoreTests", dependencies: ["RecallCore"], path: "Tests/RecallCoreTests"),
    ]
)
