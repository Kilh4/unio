// swift-tools-version: 6.0
import PackageDescription

let apple: [Platform] = [.iOS, .macOS]

let package = Package(
    name: "FeatureOnboarding",
    defaultLocalization: "ar",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "FeatureOnboarding", targets: ["FeatureOnboarding"])],
    dependencies: [
        .package(path: "../../UnioDomain"),
        .package(path: "../../UnioCore"),
        .package(path: "../../UnioDesignSystem"),
        .package(path: "../../UnioPreviewSupport"),
    ],
    targets: [
        // Views are compiled only on Apple platforms; ViewModels also build (and are tested) on Linux CI.
        .target(name: "FeatureOnboarding", dependencies: [
            "UnioDomain", "UnioCore",
            .product(name: "UnioDesignSystem", package: "UnioDesignSystem", condition: .when(platforms: apple)),
            .product(name: "UnioPreviewSupport", package: "UnioPreviewSupport"),
        ], resources: [.process("Resources")]),
        .testTarget(name: "FeatureOnboardingTests", dependencies: ["FeatureOnboarding", "UnioPreviewSupport"]),
    ]
)
