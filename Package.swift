// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "ExternalDisplayOnly",
    platforms: [.macOS(.v10_15)],
    products: [
        .executable(name: "ExternalDisplayOnly", targets: ["ExternalDisplayOnly"]),
    ],
    targets: [
        .executableTarget(
            name: "ExternalDisplayOnly",
            path: "Sources/ExternalDisplayOnly",
            resources: [.process("Resources")],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("Carbon"),
            ]
        ),
        .testTarget(
            name: "ExternalDisplayOnlyTests",
            dependencies: ["ExternalDisplayOnly"],
            path: "Tests/ExternalDisplayOnlyTests"
        ),
    ]
)
