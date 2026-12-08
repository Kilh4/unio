// swift-tools-version: 6.0
import PackageDescription

/// Shared between the app (starts/updates activities) and the widget extension (renders them).
let package = Package(
    name: "UnioLiveActivity",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "UnioLiveActivity", targets: ["UnioLiveActivity"])],
    targets: [.target(name: "UnioLiveActivity")]
)
