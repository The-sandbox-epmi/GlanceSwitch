// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "GlanceSwitch",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        // Pure engine: perception, matching, debounce/stability, and actuation.
        // No SwiftUI, so it builds and unit-tests under Command Line Tools alone, without
        // requiring the full Xcode.app install the GlanceSwitch executable target needs
        // (SwiftUI's @State/@StateObject are macro-based and the macro plugin only ships
        // inside Xcode.app).
        .target(
            name: "GlanceSwitchCore",
            path: "Sources/GlanceSwitchCore"
        ),
        .executableTarget(
            name: "GlanceSwitch",
            dependencies: ["GlanceSwitchCore"],
            path: "Sources/GlanceSwitch"
        ),
        // XCTest.framework itself isn't present under Command Line Tools (only Xcode.app
        // ships it), so verification lives in a plain executable with hand-rolled
        // assertions instead of a .testTarget — this runs today via `swift run
        // GlanceSwitchCoreSmokeTests`, and can be ported to a real XCTest target once
        // Xcode is installed.
        .executableTarget(
            name: "GlanceSwitchCoreSmokeTests",
            dependencies: ["GlanceSwitchCore"],
            path: "Sources/GlanceSwitchCoreSmokeTests"
        ),
    ]
)
