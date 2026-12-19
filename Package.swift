// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "SnipHold",
    platforms: [.macOS("14.2")],
    targets: [
        .executableTarget(name: "SnipHold"),
        .testTarget(name: "SnipHoldTests", dependencies: ["SnipHold"])
    ]
)
