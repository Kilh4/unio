// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UnioSync",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "UnioSync", targets: ["UnioSync"])],
    dependencies: [.package(path: "../UnioDomain"), .package(path: "../UnioPersistence"), .package(path: "../UnioAnnouncements")],
    targets: [
        .target(name: "UnioSync", dependencies: ["UnioDomain", "UnioPersistence", "UnioAnnouncements"]),
        .testTarget(name: "UnioSyncTests", dependencies: ["UnioSync"]),
    ]
)
