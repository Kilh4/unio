// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UnioAnnouncements",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "UnioAnnouncements", targets: ["UnioAnnouncements"])],
    dependencies: [.package(path: "../UnioDomain")],
    targets: [
        .target(name: "UnioAnnouncements", dependencies: ["UnioDomain"]),
        .testTarget(name: "UnioAnnouncementsTests", dependencies: ["UnioAnnouncements"]),
    ]
)
