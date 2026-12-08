// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UnioSIS",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "UnioSIS", targets: ["UnioSIS"])],
    dependencies: [
        .package(path: "../UnioDomain"),
        .package(path: "../UnioNetworking"),
        .package(url: "https://github.com/scinfu/SwiftSoup.git", from: "2.7.0"),
    ],
    targets: [
        .target(name: "UnioSIS", dependencies: ["UnioDomain", "UnioNetworking", "SwiftSoup"]),
        .testTarget(name: "UnioSISTests", dependencies: ["UnioSIS"], resources: [.copy("Fixtures")]),
    ]
)
