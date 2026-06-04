// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "AgentLaunch",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(name: "CodexHelperAgent", targets: ["CodexHelperAgent"]),
        .library(name: "CodexHelperCore", targets: ["CodexHelperCore"]),
    ],
    targets: [
        .target(name: "CodexHelperCore"),
        .executableTarget(
            name: "CodexHelperAgent",
            dependencies: ["CodexHelperCore"]
        ),
        .testTarget(
            name: "CodexHelperCoreTests",
            dependencies: ["CodexHelperCore"]
        ),
    ]
)
