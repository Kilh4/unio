// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UnioNetworking",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "UnioNetworking", targets: ["UnioNetworking"])],
    dependencies: [.package(path: "../UnioCore")],
    targets: [
        .target(name: "UnioNetworking", dependencies: ["UnioCore"]),
        .testTarget(name: "UnioNetworkingTests", dependencies: ["UnioNetworking"]),
    ]
)
