// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UnioSecurity",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "UnioSecurity", targets: ["UnioSecurity"])],
    dependencies: [.package(path: "../UnioCore")],
    targets: [
        .target(name: "UnioSecurity", dependencies: ["UnioCore"]),
        .testTarget(name: "UnioSecurityTests", dependencies: ["UnioSecurity"]),
    ]
)
