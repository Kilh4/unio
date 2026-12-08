// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UnioHub",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "UnioHub", targets: ["UnioHub"])],
    dependencies: [
        .package(path: "../UnioDomain"),
        .package(path: "../UnioNetworking"),
        .package(path: "../UnioSecurity"),
        .package(path: "../UnioCore"),
    ],
    targets: [
        .target(name: "UnioHub", dependencies: ["UnioDomain", "UnioNetworking", "UnioSecurity", "UnioCore"]),
        .testTarget(name: "UnioHubTests", dependencies: ["UnioHub"]),
    ]
)
