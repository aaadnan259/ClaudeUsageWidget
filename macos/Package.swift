// swift-tools-version:5.9
// Swift 5 language mode on purpose: tools 5.9 keeps the build working on Xcode 15 and 16.
import PackageDescription

let package = Package(
    // The app is called Claudial; the package and its targets keep their old names so
    // `swift run ClaudeUsageWidget` and the source layout stay as they were.
    name: "ClaudeUsageWidget",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "ClaudeUsageWidget", targets: ["ClaudeUsageWidget"]),
        .library(name: "UsageCore", targets: ["UsageCore"]),
    ],
    targets: [
        // Pure business logic (Foundation only): parsing, freshness, forecast, history,
        // activity scanning. A port of rust/src/{model.rs,data/*} with the same tests.
        .target(name: "UsageCore"),
        // The menu bar app: SwiftUI + AppKit, Keychain, URLSession.
        .executableTarget(name: "ClaudeUsageWidget", dependencies: ["UsageCore"]),
        .testTarget(name: "UsageCoreTests", dependencies: ["UsageCore"]),
    ]
)
