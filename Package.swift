// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Biseo",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "BiseoCore"),
        .executableTarget(name: "Biseo", dependencies: ["BiseoCore"]),
        .testTarget(name: "BiseoCoreTests", dependencies: ["BiseoCore"]),
    ],
    swiftLanguageModes: [.v5]
)
