// swift-tools-version: 6.0
import PackageDescription

let apple: [Platform] = [.iOS, .macOS]

let package = Package(
    name: "FeatureSchedule",
    defaultLocalization: "ar",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "FeatureSchedule", targets: ["FeatureSchedule"])],
    dependencies: [
        .package(path: "../../UnioDomain"),
        .package(path: "../../UnioCore"),
        .package(path: "../../UnioDesignSystem"),
        .package(path: "../../UnioPreviewSupport"),
    ],
    targets: [
        // Views are compiled only on Apple platforms; ViewModels also build (and are tested) on Linux CI.
        .target(name: "FeatureSchedule", dependencies: [
            "UnioDomain", "UnioCore",
            .product(name: "UnioDesignSystem", package: "UnioDesignSystem", condition: .when(platforms: apple)),
            .product(name: "UnioPreviewSupport", package: "UnioPreviewSupport"),
        ], resources: [.process("Resources")]),
        .testTarget(name: "FeatureScheduleTests", dependencies: ["FeatureSchedule", "UnioPreviewSupport"]),
    ]
)
