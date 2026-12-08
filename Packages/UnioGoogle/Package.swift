// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UnioGoogle",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "UnioGoogle", targets: ["UnioGoogle"])],
    dependencies: [
        .package(path: "../UnioDomain"),
        .package(path: "../UnioNetworking"),
        .package(path: "../UnioSecurity"),
        .package(path: "../UnioCore"),
    ],
    targets: [
        .target(name: "UnioGoogle", dependencies: ["UnioDomain", "UnioNetworking", "UnioSecurity", "UnioCore"]),
        .testTarget(name: "UnioGoogleTests", dependencies: ["UnioGoogle"]),
    ]
)
