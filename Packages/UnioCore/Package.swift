// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UnioCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "UnioCore", targets: ["UnioCore"])],
    targets: [
        .target(name: "UnioCore"),
        .testTarget(name: "UnioCoreTests", dependencies: ["UnioCore"]),
    ]
)
