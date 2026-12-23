// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "preferences",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .library(name: "Preferences", targets: ["Preferences"]),
        .library(name: "Preferences Foundation Integration", targets: ["Preferences Foundation Integration"]),
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/plist", branch: "main")
    ],
    targets: [
        .target(name: "Preferences", dependencies: [.product(name: "Plist", package: "plist")]),
        .target(
            name: "Preferences Foundation Integration",
            dependencies: [
                .target(name: "Preferences"),
                .product(name: "Plist", package: "plist"),
                .product(name: "Plist Foundation Integration", package: "plist"),
            ]
        ),
        .testTarget(
            name: "Preferences Tests",
            dependencies: [
                .target(name: "Preferences"),
                .product(name: "Plist", package: "plist"),
            ]
        ),
        .testTarget(
            name: "Preferences Foundation Integration Tests",
            dependencies: [
                .target(name: "Preferences"),
                .target(name: "Preferences Foundation Integration"),
                .product(name: "Plist", package: "plist"),
                .product(name: "Plist Foundation Integration", package: "plist"),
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
