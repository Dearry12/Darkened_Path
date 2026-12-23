// swift-tools-version:5.9
//
// Test harness for the headless game core.
// The same source files in "Darkened Path/Core" are compiled by the Xcode app
// target (synchronized folder) and by this package, so the rules can be
// unit-tested with `swift test` without launching a simulator.

import PackageDescription

let package = Package(
    name: "DarkenedPathCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "DarkenedPathCore", targets: ["DarkenedPathCore"]),
    ],
    targets: [
        .target(name: "DarkenedPathCore", path: "Darkened Path/Core"),
        .testTarget(name: "DarkenedPathCoreTests",
                    dependencies: ["DarkenedPathCore"],
                    path: "Tests/DarkenedPathCoreTests"),
    ]
)
