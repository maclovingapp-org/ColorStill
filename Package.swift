// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ColorStill",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "ColorStill", targets: ["ColorStill"]),
    ],
    targets: [
        // Platform-independent color math, formatting, parsing, contrast, history and persistence.
        .target(
            name: "ColorStillCore",
            path: "Sources/ColorStillCore"
        ),
        // The SwiftUI/AppKit application.
        .executableTarget(
            name: "ColorStill",
            dependencies: ["ColorStillCore"],
            path: "Sources/ColorStill"
        ),
        .testTarget(
            name: "ColorStillCoreTests",
            dependencies: ["ColorStillCore"],
            path: "Tests/ColorStillCoreTests"
        ),
    ],
    swiftLanguageModes: [.v6]
)
