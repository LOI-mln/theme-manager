// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "ThemeManager",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ThemeManagerCore"),
        .executableTarget(name: "ThemeManager", dependencies: ["ThemeManagerCore"]),
        .testTarget(name: "ThemeManagerCoreTests", dependencies: ["ThemeManagerCore"]),
    ]
)
