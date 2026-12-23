// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacDisplay",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "MacDisplay", targets: ["MacDisplay"]),
        .library(name: "MacDisplayCore", targets: ["MacDisplayCore"])
    ],
    targets: [
        .target(
            name: "CDisplayBridge",
            path: "Sources/CDisplayBridge",
            publicHeadersPath: "include",
            linkerSettings: [
                .linkedFramework("Foundation"),
                .linkedFramework("CoreGraphics")
            ]
        ),
        .target(
            name: "MacDisplayCore",
            dependencies: ["CDisplayBridge"],
            path: "Sources/MacDisplayCore",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("Foundation"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("IOKit")
            ]
        ),
        .executableTarget(
            name: "MacDisplay",
            dependencies: ["MacDisplayCore"],
            path: "Sources/MacDisplay",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "MacDisplayCoreTests",
            dependencies: ["MacDisplayCore"],
            path: "Tests/MacDisplayCoreTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
