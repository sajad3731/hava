// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Hava",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .library(name: "HavaCore", targets: ["HavaCore"]),
        .executable(name: "HavaApp", targets: ["HavaApp"]),
        .executable(name: "hava-check", targets: ["hava-check"])
    ],
    targets: [
        .target(
            name: "HavaCore",
            resources: [
                .process("Resources")
            ]
        ),
        .executableTarget(
            name: "HavaApp",
            dependencies: ["HavaCore"]
        ),
        .executableTarget(
            name: "hava-check",
            dependencies: ["HavaCore"]
        ),
        .testTarget(
            name: "HavaCoreTests",
            dependencies: ["HavaCore"]
        )
    ]
)
