// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ClaudeNotch",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ClaudeNotchCore"),
        .executableTarget(name: "ClaudeNotch", dependencies: ["ClaudeNotchCore"]),
        .testTarget(name: "ClaudeNotchCoreTests", dependencies: ["ClaudeNotchCore"]),
    ]
)
