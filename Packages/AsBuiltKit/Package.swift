// swift-tools-version: 5.9
import PackageDescription

// As-Built's logic, shared by the iPhone, iPad and Mac apps, and tested with `swift test` (scripts/test-kit.sh runs it
// in Swift's Linux container in cloud sessions). Nothing here imports SwiftUI, SwiftData or Apple-only frameworks.
let package = Package(
    name: "AsBuiltKit",
    platforms: [.iOS("18.0"), .macOS("15.0")],
    products: [
        .library(name: "AsBuiltCore", targets: ["AsBuiltCore"]),
    ],
    targets: [
        // The archive: assets, photos and videos, files, drawings and notes, and everything worked out from them
        // (asset matching, search, inspections, duplicates, the Trash, the dashboard's figures, title blocks).
        .target(name: "AsBuiltCore"),
        .testTarget(name: "AsBuiltCoreTests", dependencies: ["AsBuiltCore"]),
    ]
)
