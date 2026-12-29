// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "mgk_health",
    platforms: [
        .iOS("15.0")
    ],
    products: [
        // Hyphenated because Flutter's generated package asks for it that way.
        .library(name: "mgk-health", targets: ["mgk_health"])
    ],
    dependencies: [
        // Flutter writes this one beside the package at build time.
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "mgk_health",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework")
            ],
            linkerSettings: [
                .linkedFramework("HealthKit")
            ]
        )
    ]
)
