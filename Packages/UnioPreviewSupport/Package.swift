// swift-tools-version: 6.0
import PackageDescription

/// Fake data + in-memory repositories for SwiftUI previews and feature tests. Never linked into release logic.
let package = Package(
    name: "UnioPreviewSupport",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "UnioPreviewSupport", targets: ["UnioPreviewSupport"])],
    dependencies: [.package(path: "../UnioDomain")],
    targets: [
        .target(name: "UnioPreviewSupport", dependencies: ["UnioDomain"]),
        .testTarget(name: "UnioPreviewSupportTests", dependencies: ["UnioPreviewSupport"]),
    ]
)
