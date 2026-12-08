// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ajar",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "AjarCore"),
        .executableTarget(name: "Ajar", dependencies: ["AjarCore"]),
        .executableTarget(name: "AjarHelper", dependencies: ["AjarCore"]),
        .testTarget(name: "AjarCoreTests", dependencies: ["AjarCore"]),
    ],
    swiftLanguageModes: [.v5]
)
