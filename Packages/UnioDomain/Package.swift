// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UnioDomain",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "UnioDomain", targets: ["UnioDomain"])],
    targets: [
        // Pure domain: no third-party or platform UI/network/storage imports allowed.
        .target(name: "UnioDomain", swiftSettings: [.enableUpcomingFeature("ExistentialAny")]),
        .testTarget(name: "UnioDomainTests", dependencies: ["UnioDomain"]),
    ]
)
