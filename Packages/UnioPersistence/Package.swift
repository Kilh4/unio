// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UnioPersistence",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "UnioPersistence", targets: ["UnioPersistence"])],
    dependencies: [
        .package(path: "../UnioDomain"),
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
    ],
    targets: [
        .target(name: "UnioPersistence", dependencies: ["UnioDomain", .product(name: "GRDB", package: "GRDB.swift")]),
        .testTarget(name: "UnioPersistenceTests", dependencies: ["UnioPersistence"]),
    ]
)
