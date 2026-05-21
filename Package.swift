// swift-tools-version: 6.0

import PackageDescription

let commonSwiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("StrictConcurrency")
]

let package = Package(
    name: "HybridBridgeKit",
    platforms: [
        .iOS(.v13),
        .macOS(.v12)
    ],
    products: [
        .library(
            name: "HybridBridgeKit",
            targets: [
                "HybridBridgeCore",
                "HybridBridgeJavaScript",
                "HybridBridgeWebKit"
            ]
        ),
        .library(name: "HybridBridgeCore", targets: ["HybridBridgeCore"]),
        .library(name: "HybridBridgeJavaScript", targets: ["HybridBridgeJavaScript"]),
        .library(name: "HybridBridgeWebKit", targets: ["HybridBridgeWebKit"])
    ],
    targets: [
        .target(
            name: "HybridBridgeCore",
            swiftSettings: commonSwiftSettings
        ),
        .target(
            name: "HybridBridgeJavaScript",
            swiftSettings: commonSwiftSettings
        ),
        .target(
            name: "HybridBridgeWebKit",
            dependencies: [
                "HybridBridgeCore",
                "HybridBridgeJavaScript"
            ],
            swiftSettings: commonSwiftSettings
        ),
        .testTarget(
            name: "HybridBridgeCoreTests",
            dependencies: ["HybridBridgeCore"],
            swiftSettings: commonSwiftSettings
        ),
        .testTarget(
            name: "HybridBridgeJavaScriptTests",
            dependencies: ["HybridBridgeJavaScript"],
            resources: [
                .process("Fixtures")
            ],
            swiftSettings: commonSwiftSettings
        ),
        .testTarget(
            name: "HybridBridgeWebKitTests",
            dependencies: ["HybridBridgeWebKit"],
            swiftSettings: commonSwiftSettings
        )
    ],
    swiftLanguageModes: [.v6]
)
