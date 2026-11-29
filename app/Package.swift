// swift-tools-version: 6.2
// Native macOS client for Relais. No business logic here: every decision comes from the Relais server.
// Build an app bundle with scripts/bundle.sh.
import PackageDescription

let package = Package(
    name: "Relais",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(name: "Relais", path: "Sources/Relais"),
        .testTarget(name: "RelaisTests", dependencies: ["Relais"], path: "Tests/RelaisTests"),
    ]
)
