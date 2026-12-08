// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UnioPDF",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "UnioPDF", targets: ["UnioPDF"])],
    dependencies: [.package(path: "../UnioDomain")],
    targets: [
        .target(name: "UnioPDF", dependencies: ["UnioDomain"]),
        .testTarget(name: "UnioPDFTests", dependencies: ["UnioPDF"]),
    ]
)
