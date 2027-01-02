// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "preference",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .library(name: "Preference", targets: ["Preference"]),
        .library(name: "Preference Foundation Integration", targets: ["Preference Foundation Integration"]),
        .library(name: "Preference Test Support", targets: ["Preference Test Support"]),
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/plist", branch: "main"),
        .package(url: "https://github.com/rule-codes/standard-library-extensions", branch: "main"),
    ],
    targets: [
        .target(name: "Preference", dependencies: [.product(name: "Plist", package: "plist")]),
        .target(
            name: "Preference Foundation Integration",
            dependencies: [
                .target(name: "Preference"),
                .product(name: "Plist", package: "plist"),
                .product(name: "Plist Foundation Integration", package: "plist"),
            ]
        ),
        .target(
            name: "Preference Test Support",
            dependencies: [.target(name: "Preference"), .product(name: "Plist", package: "plist")],
            path: "Tests/Support"
        ),
        .testTarget(
            name: "Preference Tests",
            dependencies: [
                .target(name: "Preference"),
                .target(name: "Preference Test Support"),
                .product(name: "Plist", package: "plist"),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions"),
            ]
        ),
        .testTarget(
            name: "Preference Foundation Integration Tests",
            dependencies: [
                .target(name: "Preference"),
                .target(name: "Preference Foundation Integration"),
                .product(name: "Plist", package: "plist"),
                .product(name: "Plist Foundation Integration", package: "plist"),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
