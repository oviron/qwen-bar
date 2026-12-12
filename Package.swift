// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "QwenBar",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "QwenBarCore", targets: ["QwenBarCore"]),
        .executable(name: "QwenBar", targets: ["QwenBar"]),
    ],
    targets: [
        .target(
            name: "QwenBarCore"
        ),
        .executableTarget(
            name: "QwenBar",
            dependencies: ["QwenBarCore"]
        ),
        .testTarget(
            name: "QwenBarCoreTests",
            dependencies: ["QwenBarCore"]
        ),
    ]
)
