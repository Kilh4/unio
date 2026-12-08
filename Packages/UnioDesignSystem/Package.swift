// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UnioDesignSystem",
    defaultLocalization: "ar",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "UnioDesignSystem", targets: ["UnioDesignSystem"])],
    dependencies: [
        .package(path: "../UnioCore"),
        .package(url: "https://github.com/SFSafeSymbols/SFSafeSymbols.git", from: "6.0.0"),
        .package(url: "https://github.com/EmergeTools/Pow.git", from: "1.0.0"),
    ],
    targets: [
        .target(name: "UnioDesignSystem",
                dependencies: ["UnioCore", "SFSafeSymbols", "Pow"],
                resources: [.process("Resources")]),
    ]
)
